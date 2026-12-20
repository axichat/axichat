import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'localization/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('zh'),
    Locale('zh', 'HK'),
  ];

  /// No description provided for @emailSenderImagePreferenceSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save the image preference for this sender.'**
  String get emailSenderImagePreferenceSaveFailed;

  /// No description provided for @syncedSettingOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect this account to change this setting.'**
  String get syncedSettingOffline;

  /// No description provided for @syncedContactOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect this account to change contacts.'**
  String get syncedContactOffline;

  /// No description provided for @emailExternalImagesHidden.
  ///
  /// In en, this message translates to:
  /// **'External images are hidden'**
  String get emailExternalImagesHidden;

  /// No description provided for @emailShowImagesOnce.
  ///
  /// In en, this message translates to:
  /// **'Show once'**
  String get emailShowImagesOnce;

  /// No description provided for @emailAlwaysShowSenderImages.
  ///
  /// In en, this message translates to:
  /// **'Always show for this sender'**
  String get emailAlwaysShowSenderImages;

  /// No description provided for @attachmentUseDefaults.
  ///
  /// In en, this message translates to:
  /// **'Use defaults'**
  String get attachmentUseDefaults;

  /// No description provided for @attachmentDocumentsLabel.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get attachmentDocumentsLabel;

  /// No description provided for @attachmentArchivesLabel.
  ///
  /// In en, this message translates to:
  /// **'Archives'**
  String get attachmentArchivesLabel;

  /// No description provided for @attachmentDefaultTypes.
  ///
  /// In en, this message translates to:
  /// **'Default file types: {types}'**
  String attachmentDefaultTypes(String types);

  /// No description provided for @attachmentNoAutoDownloads.
  ///
  /// In en, this message translates to:
  /// **'No automatic downloads'**
  String get attachmentNoAutoDownloads;

  /// No description provided for @attachmentRequestRestriction.
  ///
  /// In en, this message translates to:
  /// **'Move this conversation to your inbox to download attachments.'**
  String get attachmentRequestRestriction;

  /// No description provided for @attachmentSpamRestriction.
  ///
  /// In en, this message translates to:
  /// **'Attachments are unavailable in Spam.'**
  String get attachmentSpamRestriction;

  /// No description provided for @attachmentBlockRestriction.
  ///
  /// In en, this message translates to:
  /// **'Unblock this conversation to download attachments.'**
  String get attachmentBlockRestriction;

  /// No description provided for @attachmentImagesInChatsHint.
  ///
  /// In en, this message translates to:
  /// **'Auto-download images in the inbox, including those from new senders.'**
  String get attachmentImagesInChatsHint;

  /// No description provided for @recipientProtocolConflict.
  ///
  /// In en, this message translates to:
  /// **'Remove this recipient before choosing a different delivery method.'**
  String get recipientProtocolConflict;

  /// No description provided for @recipientsPreferEmail.
  ///
  /// In en, this message translates to:
  /// **'Prefer Email'**
  String get recipientsPreferEmail;

  /// No description provided for @recipientsPreferXmpp.
  ///
  /// In en, this message translates to:
  /// **'Prefer XMPP'**
  String get recipientsPreferXmpp;

  /// No description provided for @recipientProtocolFixed.
  ///
  /// In en, this message translates to:
  /// **'This conversation already uses a different delivery method.'**
  String get recipientProtocolFixed;

  /// No description provided for @blocklistAddressUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{address} can’t be blocked using {protocol}.'**
  String blocklistAddressUnsupported(String address, String protocol);

  /// No description provided for @blocklistBlockOn.
  ///
  /// In en, this message translates to:
  /// **'Block on'**
  String get blocklistBlockOn;

  /// No description provided for @blocklistOwnXmppAddress.
  ///
  /// In en, this message translates to:
  /// **'You can’t block your own XMPP address on this account.'**
  String get blocklistOwnXmppAddress;

  /// No description provided for @blocklistAllMyAccounts.
  ///
  /// In en, this message translates to:
  /// **'All my accounts'**
  String get blocklistAllMyAccounts;

  /// No description provided for @blocklistAddresses.
  ///
  /// In en, this message translates to:
  /// **'Addresses'**
  String get blocklistAddresses;

  /// No description provided for @historySentLabel.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get historySentLabel;

  /// No description provided for @historyChecked.
  ///
  /// In en, this message translates to:
  /// **'{n} checked'**
  String historyChecked(int n);

  /// No description provided for @historyCheckedOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{n}/{total} checked'**
  String historyCheckedOfTotal(int n, int total);

  /// No description provided for @historyProviderSentFolder.
  ///
  /// In en, this message translates to:
  /// **'Marked as Sent by your provider'**
  String get historyProviderSentFolder;

  /// No description provided for @historyFolderListHelp.
  ///
  /// In en, this message translates to:
  /// **'Which folders are listed?'**
  String get historyFolderListHelp;

  /// No description provided for @historyCountHelp.
  ///
  /// In en, this message translates to:
  /// **'Why are the counts different?'**
  String get historyCountHelp;

  /// No description provided for @historySkippedHelp.
  ///
  /// In en, this message translates to:
  /// **'These emails weren’t added to a conversation. Possible reasons include unreadable content, addresses that couldn’t be matched, or a sending address awaiting confirmation.'**
  String get historySkippedHelp;

  /// No description provided for @historyStoredCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{No messages on this device yet} =1{1 message on this device} other{{n} messages on this device}}'**
  String historyStoredCount(int n);

  /// No description provided for @historyCurrentSentFolder.
  ///
  /// In en, this message translates to:
  /// **'Current Sent folder: {folder}'**
  String historyCurrentSentFolder(String folder);

  /// No description provided for @historyUseFolder.
  ///
  /// In en, this message translates to:
  /// **'Use this folder'**
  String get historyUseFolder;

  /// No description provided for @historyFolderOptions.
  ///
  /// In en, this message translates to:
  /// **'Inbox is imported separately. The list shows other readable folders, except those marked as Trash, Junk, Drafts, All Mail or Flagged. The other folders stay on the server.'**
  String get historyFolderOptions;

  /// No description provided for @historyXmppCheckedHelp.
  ///
  /// In en, this message translates to:
  /// **'The archive can also contain receipts, chat updates and messages already on this device.'**
  String get historyXmppCheckedHelp;

  /// No description provided for @historyEmailCheckedHelp.
  ///
  /// In en, this message translates to:
  /// **'Emails already on this device are skipped when counting new imports.'**
  String get historyEmailCheckedHelp;

  /// No description provided for @historyImportedTotal.
  ///
  /// In en, this message translates to:
  /// **'{n} imported'**
  String historyImportedTotal(int n);

  /// No description provided for @historySyncFailed.
  ///
  /// In en, this message translates to:
  /// **'History sync failed'**
  String get historySyncFailed;

  /// No description provided for @historyRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry history'**
  String get historyRetry;

  /// No description provided for @historyInboxLabel.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get historyInboxLabel;

  /// No description provided for @historyNoSentFolder.
  ///
  /// In en, this message translates to:
  /// **'Sent folder unavailable'**
  String get historyNoSentFolder;

  /// No description provided for @historyReviewAliases.
  ///
  /// In en, this message translates to:
  /// **'Review aliases'**
  String get historyReviewAliases;

  /// No description provided for @historySelectSentFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose Sent folder'**
  String get historySelectSentFolder;

  /// No description provided for @historySentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No Sent folder is available to import.'**
  String get historySentUnavailable;

  /// No description provided for @historyConfirmAlias.
  ///
  /// In en, this message translates to:
  /// **'Use {address} as an alias for this mailbox’s history'**
  String historyConfirmAlias(String address);

  /// No description provided for @xmppDomainBlockManagement.
  ///
  /// In en, this message translates to:
  /// **'The domain {domain} is blocked. Manage this rule in Settings → Blocklist.'**
  String xmppDomainBlockManagement(String domain);

  /// No description provided for @blocklistManage.
  ///
  /// In en, this message translates to:
  /// **'Manage blocking'**
  String get blocklistManage;

  /// No description provided for @emailBlockRuleRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed the block for {address} ({scope}).'**
  String emailBlockRuleRemoved(String address, String scope);

  /// No description provided for @emailBlockRuleRemovedStillBlocked.
  ///
  /// In en, this message translates to:
  /// **'Removed the block for {address} ({scope}). Still blocked on {remaining}.'**
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  );

  /// No description provided for @emailInternetMessageIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Message-ID'**
  String get emailInternetMessageIdLabel;

  /// No description provided for @emailMailingListLabel.
  ///
  /// In en, this message translates to:
  /// **'Mailing list'**
  String get emailMailingListLabel;

  /// No description provided for @homeTabNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get homeTabNew;

  /// No description provided for @emailBlockMailboxDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies to {mailbox}.'**
  String emailBlockMailboxDescription(String mailbox);

  /// No description provided for @emailGlobalBlockManagement.
  ///
  /// In en, this message translates to:
  /// **'This sender is blocked on all email accounts. Manage this rule in Settings → Blocklist.'**
  String get emailGlobalBlockManagement;

  /// No description provided for @blocklistChooseTarget.
  ///
  /// In en, this message translates to:
  /// **'Choose where to block'**
  String get blocklistChooseTarget;

  /// No description provided for @blocklistSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The server applied the change. The blocklist could not be saved on this device.'**
  String get blocklistSaveFailed;

  /// No description provided for @emailBlockAllAccountsDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies to this sender across all your email accounts in Axichat.'**
  String get emailBlockAllAccountsDescription;

  /// No description provided for @emailBlockRuleChanged.
  ///
  /// In en, this message translates to:
  /// **'The saved block setting changed.'**
  String get emailBlockRuleChanged;

  /// No description provided for @emailBlockProjectionPending.
  ///
  /// In en, this message translates to:
  /// **'Saved in Axichat. Mailbox changes are waiting to sync.'**
  String get emailBlockProjectionPending;

  /// No description provided for @spamSourceProviderShort.
  ///
  /// In en, this message translates to:
  /// **'Provider Spam'**
  String get spamSourceProviderShort;

  /// No description provided for @spamSourceAxichatShort.
  ///
  /// In en, this message translates to:
  /// **'Axichat spam rule'**
  String get spamSourceAxichatShort;

  /// No description provided for @draftSendingAccountsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sending accounts'**
  String draftSendingAccountsCount(int count);

  /// No description provided for @draftSendingAccountUnselected.
  ///
  /// In en, this message translates to:
  /// **'Sending account not selected'**
  String get draftSendingAccountUnselected;

  /// No description provided for @senderNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Not in your contacts'**
  String get senderNotSaved;

  /// No description provided for @senderSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved in Contacts'**
  String get senderSaved;

  /// No description provided for @senderInChats.
  ///
  /// In en, this message translates to:
  /// **'In inbox'**
  String get senderInChats;

  /// No description provided for @senderActionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This action is unavailable for this account.'**
  String get senderActionUnavailable;

  /// No description provided for @senderContactRequired.
  ///
  /// In en, this message translates to:
  /// **'Remove this contact before moving the conversation to Unknown senders.'**
  String get senderContactRequired;

  /// No description provided for @senderContactUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update this contact.'**
  String get senderContactUpdateFailed;

  /// No description provided for @providerSpamMovedToInbox.
  ///
  /// In en, this message translates to:
  /// **'Moved to the mailbox’s Inbox.'**
  String get providerSpamMovedToInbox;

  /// No description provided for @providerSpamMovedToSpam.
  ///
  /// In en, this message translates to:
  /// **'Moved to the mailbox’s Spam/Junk folder.'**
  String get providerSpamMovedToSpam;

  /// No description provided for @spamProviderStillFiltered.
  ///
  /// In en, this message translates to:
  /// **'This conversation is still filtered in Axichat.'**
  String get spamProviderStillFiltered;

  /// No description provided for @messageRequestsSummary.
  ///
  /// In en, this message translates to:
  /// **'{conversations, plural, one{1 conversation} other{{conversations} conversations}} · {unread, plural, one{1 unread message} other{{unread} unread messages}}'**
  String messageRequestsSummary(int conversations, int unread);

  /// No description provided for @chatAxichatInviteAddCompact.
  ///
  /// In en, this message translates to:
  /// **'Add Axichat invitation'**
  String get chatAxichatInviteAddCompact;

  /// No description provided for @conversationAccountXmppOnly.
  ///
  /// In en, this message translates to:
  /// **'XMPP only'**
  String get conversationAccountXmppOnly;

  /// No description provided for @recipientTransportsMixed.
  ///
  /// In en, this message translates to:
  /// **'Mixed'**
  String get recipientTransportsMixed;

  /// No description provided for @recipientModeConflict.
  ///
  /// In en, this message translates to:
  /// **'Move or remove recipients in the other section first.'**
  String get recipientModeConflict;

  /// No description provided for @recipientMoveToTransport.
  ///
  /// In en, this message translates to:
  /// **'Move to {transport}'**
  String recipientMoveToTransport(String transport);

  /// No description provided for @noSendingAccountForRecipients.
  ///
  /// In en, this message translates to:
  /// **'No account can reach all recipients.'**
  String get noSendingAccountForRecipients;

  /// No description provided for @conversationAccountEmailOnly.
  ///
  /// In en, this message translates to:
  /// **'Email only'**
  String get conversationAccountEmailOnly;

  /// No description provided for @conversationAccountMixedTransports.
  ///
  /// In en, this message translates to:
  /// **'Mixed recipients not supported'**
  String get conversationAccountMixedTransports;

  /// No description provided for @conversationAccountDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled in Settings'**
  String get conversationAccountDisabled;

  /// No description provided for @conversationAccountSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get conversationAccountSignInRequired;

  /// No description provided for @conversationAccountAccessUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm email sending access'**
  String get conversationAccountAccessUnknown;

  /// No description provided for @conversationAccountPlanRestricted.
  ///
  /// In en, this message translates to:
  /// **'External sending access is unavailable'**
  String get conversationAccountPlanRestricted;

  /// Label below the address of the account the conversation currently uses.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get conversationAccountCurrent;

  /// No description provided for @chatsRemoveConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove {chatTitle} from the chat list? Messages will be kept unless you also choose to delete them.'**
  String chatsRemoveConfirmMessage(Object chatTitle);

  /// No description provided for @chatSelectionRemoveConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Remove 1 chat from the chat list? Messages will be kept unless you also choose to delete them.} other {Remove # chats from the chat list? Messages will be kept unless you also choose to delete them.}}'**
  String chatSelectionRemoveConfirmMessage(num count);

  /// No description provided for @settingsCurrentPlan.
  ///
  /// In en, this message translates to:
  /// **'Sending access'**
  String get settingsCurrentPlan;

  /// No description provided for @settingsPlanFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get settingsPlanFree;

  /// No description provided for @settingsPlanPro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get settingsPlanPro;

  /// No description provided for @settingsPlanUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get settingsPlanUnavailable;

  /// No description provided for @settingsSubscriptionManagement.
  ///
  /// In en, this message translates to:
  /// **'Manage your subscription at axi.chat.'**
  String get settingsSubscriptionManagement;

  /// No description provided for @chatSettingsChattingWith.
  ///
  /// In en, this message translates to:
  /// **'Chatting with'**
  String get chatSettingsChattingWith;

  /// No description provided for @chatSettingsSendingFrom.
  ///
  /// In en, this message translates to:
  /// **'Sending from'**
  String get chatSettingsSendingFrom;

  /// No description provided for @linkedAccountsPushNotice.
  ///
  /// In en, this message translates to:
  /// **'Notifications from connected accounts depend on this device checking for new messages.'**
  String get linkedAccountsPushNotice;

  /// No description provided for @meetingConferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Online access'**
  String get meetingConferenceLabel;

  /// No description provided for @meetingConferenceLinkLabel.
  ///
  /// In en, this message translates to:
  /// **'Video or call link'**
  String get meetingConferenceLinkLabel;

  /// No description provided for @meetingJoinConference.
  ///
  /// In en, this message translates to:
  /// **'Join meeting'**
  String get meetingJoinConference;

  /// No description provided for @meetingDialInLabel.
  ///
  /// In en, this message translates to:
  /// **'Dial-in'**
  String get meetingDialInLabel;

  /// No description provided for @meetingEventPageLabel.
  ///
  /// In en, this message translates to:
  /// **'Event page'**
  String get meetingEventPageLabel;

  /// No description provided for @meetingConferenceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid, complete call link.'**
  String get meetingConferenceInvalid;

  /// No description provided for @chatsDeleteLocalConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete {chatTitle} and its messages from this device only?'**
  String chatsDeleteLocalConfirmMessage(Object chatTitle);

  /// No description provided for @chatSelectionDeleteLocalConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Delete 1 chat and its messages from this device only?} other {Delete # chats and their messages from this device only?}}'**
  String chatSelectionDeleteLocalConfirmMessage(num count);

  /// No description provided for @calendarCompletedTasksHidden.
  ///
  /// In en, this message translates to:
  /// **'Completed tasks hidden.'**
  String get calendarCompletedTasksHidden;

  /// No description provided for @calendarCompletedTasksShown.
  ///
  /// In en, this message translates to:
  /// **'Completed tasks shown.'**
  String get calendarCompletedTasksShown;

  /// No description provided for @calendarNothingToUndo.
  ///
  /// In en, this message translates to:
  /// **'No changes to undo.'**
  String get calendarNothingToUndo;

  /// No description provided for @calendarNothingToRedo.
  ///
  /// In en, this message translates to:
  /// **'No changes to redo.'**
  String get calendarNothingToRedo;

  /// No description provided for @calendarAlreadyOnToday.
  ///
  /// In en, this message translates to:
  /// **'The calendar is already on today.'**
  String get calendarAlreadyOnToday;

  /// No description provided for @chatDeleteForMe.
  ///
  /// In en, this message translates to:
  /// **'Delete on this device'**
  String get chatDeleteForMe;

  /// No description provided for @chatDeleteForMeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this message from this device? It will remain on your other devices.'**
  String get chatDeleteForMeConfirm;

  /// No description provided for @chatDeleteEmail.
  ///
  /// In en, this message translates to:
  /// **'Delete email'**
  String get chatDeleteEmail;

  /// No description provided for @chatMailboxDeletionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The mailbox copy of this email could not be identified.'**
  String get chatMailboxDeletionUnavailable;

  /// No description provided for @chatDeleteEmailConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this email from this device and your mailbox? Downloaded copies on other devices may remain.'**
  String get chatDeleteEmailConfirm;

  /// No description provided for @chatDeletionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Message deleted.'**
  String get chatDeletionSuccess;

  /// No description provided for @chatDeletionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the message. Try again.'**
  String get chatDeletionFailed;

  /// No description provided for @notificationChannelTransfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get notificationChannelTransfers;

  /// No description provided for @calendarPriorityLabel.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get calendarPriorityLabel;

  /// No description provided for @keyboardShortcutNextControl.
  ///
  /// In en, this message translates to:
  /// **'Next control'**
  String get keyboardShortcutNextControl;

  /// No description provided for @keyboardShortcutPreviousControl.
  ///
  /// In en, this message translates to:
  /// **'Previous control'**
  String get keyboardShortcutPreviousControl;

  /// No description provided for @keyboardShortcutNextRegion.
  ///
  /// In en, this message translates to:
  /// **'Next section'**
  String get keyboardShortcutNextRegion;

  /// No description provided for @keyboardShortcutPreviousRegion.
  ///
  /// In en, this message translates to:
  /// **'Previous section'**
  String get keyboardShortcutPreviousRegion;

  /// No description provided for @keyboardShortcutMoveWithinList.
  ///
  /// In en, this message translates to:
  /// **'Move within lists and menus'**
  String get keyboardShortcutMoveWithinList;

  /// No description provided for @keyboardShortcutCloseSurface.
  ///
  /// In en, this message translates to:
  /// **'Close menu or dialog'**
  String get keyboardShortcutCloseSurface;

  /// No description provided for @keyboardShortcutAddRecipient.
  ///
  /// In en, this message translates to:
  /// **'Add recipient'**
  String get keyboardShortcutAddRecipient;

  /// No description provided for @chatAxichatInviteAction.
  ///
  /// In en, this message translates to:
  /// **'Invite to Axichat'**
  String get chatAxichatInviteAction;

  /// No description provided for @chatAxichatInvitePrompt.
  ///
  /// In en, this message translates to:
  /// **'Invite to Axichat'**
  String get chatAxichatInvitePrompt;

  /// No description provided for @chatAxichatInviteAdd.
  ///
  /// In en, this message translates to:
  /// **'Add invitation text'**
  String get chatAxichatInviteAdd;

  /// No description provided for @chatAxichatInviteDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss invitation prompt'**
  String get chatAxichatInviteDismiss;

  /// No description provided for @chatAxichatInviteBody.
  ///
  /// In en, this message translates to:
  /// **'Message me on Axichat: {url}'**
  String chatAxichatInviteBody(String url);

  /// No description provided for @chatAxichatInvitePreferenceFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update your invitation preference. Please try again.'**
  String get chatAxichatInvitePreferenceFailed;

  /// No description provided for @calendarReminderInactiveStart.
  ///
  /// In en, this message translates to:
  /// **'Inactive until a start time is set.'**
  String get calendarReminderInactiveStart;

  /// No description provided for @calendarReminderInactiveDeadline.
  ///
  /// In en, this message translates to:
  /// **'Inactive until a deadline is set.'**
  String get calendarReminderInactiveDeadline;

  /// No description provided for @calendarReminderSelectionInactive.
  ///
  /// In en, this message translates to:
  /// **'Reminders stay inactive on tasks without the corresponding start or deadline.'**
  String get calendarReminderSelectionInactive;

  /// No description provided for @meetingLocalRemindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Your reminders'**
  String get meetingLocalRemindersTitle;

  /// No description provided for @meetingReminderSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your reminder preferences. Try again.'**
  String get meetingReminderSaveFailed;

  /// No description provided for @meetingEndedReadOnly.
  ///
  /// In en, this message translates to:
  /// **'This meeting has ended. You can no longer change it.'**
  String get meetingEndedReadOnly;

  /// No description provided for @meetingReminderNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Your reminder changes weren’t saved before the meeting ended.'**
  String get meetingReminderNotSaved;

  /// No description provided for @meetingReviewOutdated.
  ///
  /// In en, this message translates to:
  /// **'The meeting changed while you were reviewing it. Review it again before sending.'**
  String get meetingReviewOutdated;

  /// No description provided for @meetingPreviousSendCompleted.
  ///
  /// In en, this message translates to:
  /// **'Previous email submitted for sending'**
  String get meetingPreviousSendCompleted;

  /// No description provided for @meetingPreviousSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Previous send: failed'**
  String get meetingPreviousSendFailed;

  /// No description provided for @meetingPreviousSendNotAttempted.
  ///
  /// In en, this message translates to:
  /// **'Previous send: not attempted'**
  String get meetingPreviousSendNotAttempted;

  /// No description provided for @meetingFloatingTimeZoneHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for floating time (no time zone).'**
  String get meetingFloatingTimeZoneHint;

  /// The title of the application
  ///
  /// In en, this message translates to:
  /// **'Axichat'**
  String get appTitle;

  /// No description provided for @desktopMenuFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get desktopMenuFile;

  /// No description provided for @desktopMenuEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get desktopMenuEdit;

  /// No description provided for @desktopMenuView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get desktopMenuView;

  /// No description provided for @desktopMenuWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get desktopMenuWindow;

  /// No description provided for @desktopMenuSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings…'**
  String get desktopMenuSettings;

  /// No description provided for @commonUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get commonUndo;

  /// No description provided for @commonRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get commonRedo;

  /// No description provided for @homeTabChats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get homeTabChats;

  /// No description provided for @homeTabContacts.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get homeTabContacts;

  /// No description provided for @homeBottomNavHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeBottomNavHome;

  /// No description provided for @homeTabDrafts.
  ///
  /// In en, this message translates to:
  /// **'Drafts'**
  String get homeTabDrafts;

  /// No description provided for @homeTabFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get homeTabFolders;

  /// No description provided for @homeTabImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get homeTabImportant;

  /// No description provided for @homeTabSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get homeTabSpam;

  /// No description provided for @homeTabBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get homeTabBlocked;

  /// No description provided for @homeFoldersCustomComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Custom folders coming soon'**
  String get homeFoldersCustomComingSoon;

  /// No description provided for @folderPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Add to folder'**
  String get folderPickerTitle;

  /// No description provided for @folderPickerEmpty.
  ///
  /// In en, this message translates to:
  /// **'Create a folder to save this message.'**
  String get folderPickerEmpty;

  /// No description provided for @folderPickerAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add this message to the folder.'**
  String get folderPickerAddFailed;

  /// No description provided for @folderPickerUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update this folder.'**
  String get folderPickerUpdateFailed;

  /// No description provided for @folderPickerRuleDerived.
  ///
  /// In en, this message translates to:
  /// **'Applied by contact rule'**
  String get folderPickerRuleDerived;

  /// No description provided for @folderSystemReceipts.
  ///
  /// In en, this message translates to:
  /// **'Receipts'**
  String get folderSystemReceipts;

  /// No description provided for @folderSystemMarketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing'**
  String get folderSystemMarketing;

  /// No description provided for @folderSystemNewsletters.
  ///
  /// In en, this message translates to:
  /// **'Newsletters'**
  String get folderSystemNewsletters;

  /// No description provided for @folderCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get folderCreateTitle;

  /// No description provided for @folderCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get folderCreateAction;

  /// No description provided for @folderCreateAndAddAction.
  ///
  /// In en, this message translates to:
  /// **'Create and add'**
  String get folderCreateAndAddAction;

  /// No description provided for @folderCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create this folder.'**
  String get folderCreateFailed;

  /// No description provided for @folderNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderNameLabel;

  /// No description provided for @folderNameEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Enter a folder name.'**
  String get folderNameEmptyError;

  /// No description provided for @folderNameReservedError.
  ///
  /// In en, this message translates to:
  /// **'That folder name is reserved.'**
  String get folderNameReservedError;

  /// No description provided for @folderNameDuplicateError.
  ///
  /// In en, this message translates to:
  /// **'A folder with that name already exists.'**
  String get folderNameDuplicateError;

  /// No description provided for @folderNameTooLongError.
  ///
  /// In en, this message translates to:
  /// **'Folder names must be 128 bytes or less.'**
  String get folderNameTooLongError;

  /// No description provided for @folderMessagesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No messages in this folder yet'**
  String get folderMessagesEmpty;

  /// No description provided for @folderRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove from folder'**
  String get folderRemoveMessage;

  /// No description provided for @folderRemoveMessageFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove this message from the folder.'**
  String get folderRemoveMessageFailed;

  /// No description provided for @contactFolderRuleAction.
  ///
  /// In en, this message translates to:
  /// **'File incoming items in...'**
  String get contactFolderRuleAction;

  /// No description provided for @contactFolderRuleMessagesAction.
  ///
  /// In en, this message translates to:
  /// **'File incoming messages in...'**
  String get contactFolderRuleMessagesAction;

  /// No description provided for @contactFolderRuleEmailsAction.
  ///
  /// In en, this message translates to:
  /// **'File incoming emails in...'**
  String get contactFolderRuleEmailsAction;

  /// No description provided for @contactFolderRuleMessagesAndEmailsAction.
  ///
  /// In en, this message translates to:
  /// **'File incoming messages and emails in...'**
  String get contactFolderRuleMessagesAndEmailsAction;

  /// No description provided for @contactFolderRuleTitle.
  ///
  /// In en, this message translates to:
  /// **'File incoming items in folder'**
  String get contactFolderRuleTitle;

  /// No description provided for @contactFolderRuleMessagesTitle.
  ///
  /// In en, this message translates to:
  /// **'File incoming messages in folder'**
  String get contactFolderRuleMessagesTitle;

  /// No description provided for @contactFolderRuleEmailsTitle.
  ///
  /// In en, this message translates to:
  /// **'File incoming emails in folder'**
  String get contactFolderRuleEmailsTitle;

  /// No description provided for @contactFolderRuleMessagesAndEmailsTitle.
  ///
  /// In en, this message translates to:
  /// **'File incoming messages and emails in folder'**
  String get contactFolderRuleMessagesAndEmailsTitle;

  /// No description provided for @contactFolderRuleClear.
  ///
  /// In en, this message translates to:
  /// **'Clear rule'**
  String get contactFolderRuleClear;

  /// No description provided for @contactFolderRuleFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update this contact folder rule.'**
  String get contactFolderRuleFailed;

  /// No description provided for @homeNoModules.
  ///
  /// In en, this message translates to:
  /// **'No modules available'**
  String get homeNoModules;

  /// No description provided for @homeRailShowMenu.
  ///
  /// In en, this message translates to:
  /// **'Show menu'**
  String get homeRailShowMenu;

  /// No description provided for @homeRailHideMenu.
  ///
  /// In en, this message translates to:
  /// **'Hide menu'**
  String get homeRailHideMenu;

  /// Semantic label for the draggable wide home split divider.
  ///
  /// In en, this message translates to:
  /// **'Resize left pane'**
  String get homeSplitResizeLeftPane;

  /// Semantic value announced while resizing the wide home split divider.
  ///
  /// In en, this message translates to:
  /// **'Left pane width: {percent}%'**
  String homeSplitLeftPaneWidth(int percent);

  /// No description provided for @homeRailCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get homeRailCalendar;

  /// No description provided for @homeSyncTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get homeSyncTooltip;

  /// No description provided for @homeSearchPlaceholderTabs.
  ///
  /// In en, this message translates to:
  /// **'Search tabs'**
  String get homeSearchPlaceholderTabs;

  /// No description provided for @homeSearchPlaceholderForTab.
  ///
  /// In en, this message translates to:
  /// **'Search {tab}'**
  String homeSearchPlaceholderForTab(Object tab);

  /// No description provided for @homeSearchOnDeviceMessagesPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search on-device messages'**
  String get homeSearchOnDeviceMessagesPlaceholder;

  /// No description provided for @homeSearchFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Filter: {filter}'**
  String homeSearchFilterLabel(Object filter);

  /// No description provided for @blocklistFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All blocked'**
  String get blocklistFilterAll;

  /// No description provided for @draftsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All drafts'**
  String get draftsFilterAll;

  /// No description provided for @draftsFilterAttachments.
  ///
  /// In en, this message translates to:
  /// **'With attachments'**
  String get draftsFilterAttachments;

  /// No description provided for @chatsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get chatsFilterAll;

  /// No description provided for @chatsFilterContacts.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get chatsFilterContacts;

  /// No description provided for @chatsFilterNonContacts.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get chatsFilterNonContacts;

  /// No description provided for @chatsFilterXmppOnly.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chatsFilterXmppOnly;

  /// No description provided for @chatsFilterEmailOnly.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get chatsFilterEmailOnly;

  /// No description provided for @chatsFilterHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get chatsFilterHidden;

  /// No description provided for @spamFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All spam'**
  String get spamFilterAll;

  /// No description provided for @spamFilterEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get spamFilterEmail;

  /// No description provided for @spamFilterXmpp.
  ///
  /// In en, this message translates to:
  /// **'XMPP'**
  String get spamFilterXmpp;

  /// No description provided for @chatFilterDirectOnly.
  ///
  /// In en, this message translates to:
  /// **'Direct only'**
  String get chatFilterDirectOnly;

  /// No description provided for @chatFilterAllWithContact.
  ///
  /// In en, this message translates to:
  /// **'All with contact'**
  String get chatFilterAllWithContact;

  /// No description provided for @chatSearchMessages.
  ///
  /// In en, this message translates to:
  /// **'Search messages'**
  String get chatSearchMessages;

  /// No description provided for @chatSearchOnDeviceEmailPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search on-device email'**
  String get chatSearchOnDeviceEmailPlaceholder;

  /// No description provided for @chatSearchSortNewestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get chatSearchSortNewestFirst;

  /// No description provided for @chatSearchSortOldestFirst.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get chatSearchSortOldestFirst;

  /// No description provided for @chatSearchAnySubject.
  ///
  /// In en, this message translates to:
  /// **'Any subject'**
  String get chatSearchAnySubject;

  /// No description provided for @chatSearchExcludeSubject.
  ///
  /// In en, this message translates to:
  /// **'Exclude subject'**
  String get chatSearchExcludeSubject;

  /// No description provided for @chatSearchImportantOnly.
  ///
  /// In en, this message translates to:
  /// **'Important only'**
  String get chatSearchImportantOnly;

  /// No description provided for @chatSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Search failed'**
  String get chatSearchFailed;

  /// No description provided for @chatSearchInProgress.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get chatSearchInProgress;

  /// No description provided for @chatSearchEmptyPrompt.
  ///
  /// In en, this message translates to:
  /// **'Matches will appear in the conversation below.'**
  String get chatSearchEmptyPrompt;

  /// No description provided for @chatSearchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches. Adjust filters or try another query.'**
  String get chatSearchNoMatches;

  /// No description provided for @chatSearchMatchCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} match shown below.} other {{count} matches shown below.}}'**
  String chatSearchMatchCount(num count);

  /// No description provided for @emailSearchOnDeviceHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Run email history import from {location} to include older email.'**
  String emailSearchOnDeviceHistoryHint(String location);

  /// No description provided for @filterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter • {label}'**
  String filterTooltip(Object label);

  /// No description provided for @chatSearchClose.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get chatSearchClose;

  /// No description provided for @chatEmailWebViewTipTitle.
  ///
  /// In en, this message translates to:
  /// **'View full email'**
  String get chatEmailWebViewTipTitle;

  /// No description provided for @chatEmailWebViewTipDescription.
  ///
  /// In en, this message translates to:
  /// **'Tap the message bubble to open the full email view.'**
  String get chatEmailWebViewTipDescription;

  /// No description provided for @commonSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get commonSearch;

  /// No description provided for @commonClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClear;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// Button label for connecting an existing account.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get commonConnect;

  /// No description provided for @commonSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get commonSort;

  /// No description provided for @commonFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get commonFilter;

  /// No description provided for @commonLabeledValue.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String commonLabeledValue(Object label, Object value);

  /// No description provided for @spamEmpty.
  ///
  /// In en, this message translates to:
  /// **'No spam yet'**
  String get spamEmpty;

  /// No description provided for @spamMoveToInbox.
  ///
  /// In en, this message translates to:
  /// **'Not spam'**
  String get spamMoveToInbox;

  /// No description provided for @spamMoveToastTitle.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get spamMoveToastTitle;

  /// No description provided for @spamMoveToastMessage.
  ///
  /// In en, this message translates to:
  /// **'Axichat no longer marks {chatTitle} as spam.'**
  String spamMoveToastMessage(Object chatTitle);

  /// No description provided for @chatSpamUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update spam status.'**
  String get chatSpamUpdateFailed;

  /// No description provided for @chatSpamSent.
  ///
  /// In en, this message translates to:
  /// **'Sent {chatTitle} to spam.'**
  String chatSpamSent(Object chatTitle);

  /// No description provided for @chatSpamRestored.
  ///
  /// In en, this message translates to:
  /// **'Removed the sender filter for {chatTitle}.'**
  String chatSpamRestored(Object chatTitle);

  /// No description provided for @chatSpamReportedTitle.
  ///
  /// In en, this message translates to:
  /// **'Reported'**
  String get chatSpamReportedTitle;

  /// No description provided for @chatSpamRestoredTitle.
  ///
  /// In en, this message translates to:
  /// **'Restored'**
  String get chatSpamRestoredTitle;

  /// No description provided for @chatMembersLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading members'**
  String get chatMembersLoading;

  /// No description provided for @chatMembersLoadingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Loading members…'**
  String get chatMembersLoadingEllipsis;

  /// No description provided for @chatAttachmentConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Load attachment?'**
  String get chatAttachmentConfirmTitle;

  /// No description provided for @chatAttachmentConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Only load attachments from senders you trust.\n\nContinue loading from {sender}?'**
  String chatAttachmentConfirmMessage(Object sender);

  /// No description provided for @chatAttachmentConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get chatAttachmentConfirmButton;

  /// No description provided for @attachmentGalleryRosterTrustLabel.
  ///
  /// In en, this message translates to:
  /// **'Automatically download files from this user'**
  String get attachmentGalleryRosterTrustLabel;

  /// No description provided for @attachmentGalleryRosterTrustHint.
  ///
  /// In en, this message translates to:
  /// **'You can turn this off later in chat settings.'**
  String get attachmentGalleryRosterTrustHint;

  /// No description provided for @attachmentGalleryChatTrustLabel.
  ///
  /// In en, this message translates to:
  /// **'Always allow attachments in this chat'**
  String get attachmentGalleryChatTrustLabel;

  /// No description provided for @attachmentGalleryChatTrustHint.
  ///
  /// In en, this message translates to:
  /// **'You can turn this off later in chat settings.'**
  String get attachmentGalleryChatTrustHint;

  /// No description provided for @attachmentGalleryRosterErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Unable to add contact'**
  String get attachmentGalleryRosterErrorTitle;

  /// No description provided for @attachmentGalleryRosterErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Downloaded this attachment once, but automatic downloads are still disabled.'**
  String get attachmentGalleryRosterErrorMessage;

  /// No description provided for @attachmentGalleryErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Unable to load attachments.'**
  String get attachmentGalleryErrorMessage;

  /// No description provided for @attachmentGallerySortFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get attachmentGallerySortFilterLabel;

  /// No description provided for @attachmentGalleryTypeFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get attachmentGalleryTypeFilterLabel;

  /// No description provided for @attachmentGallerySourceFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get attachmentGallerySourceFilterLabel;

  /// No description provided for @attachmentGalleryFilterTriggerLabel.
  ///
  /// In en, this message translates to:
  /// **'{filter}: {value}'**
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value);

  /// No description provided for @attachmentGalleryAllLabel.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get attachmentGalleryAllLabel;

  /// No description provided for @attachmentGalleryImagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get attachmentGalleryImagesLabel;

  /// No description provided for @attachmentGalleryVideosLabel.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get attachmentGalleryVideosLabel;

  /// No description provided for @attachmentGalleryFilesLabel.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get attachmentGalleryFilesLabel;

  /// No description provided for @attachmentGallerySentLabel.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get attachmentGallerySentLabel;

  /// No description provided for @attachmentGalleryReceivedLabel.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get attachmentGalleryReceivedLabel;

  /// No description provided for @attachmentGalleryMetaSeparator.
  ///
  /// In en, this message translates to:
  /// **' - '**
  String get attachmentGalleryMetaSeparator;

  /// No description provided for @attachmentGalleryLayoutGridLabel.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get attachmentGalleryLayoutGridLabel;

  /// No description provided for @attachmentGalleryLayoutListLabel.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get attachmentGalleryLayoutListLabel;

  /// No description provided for @attachmentGallerySortNameAscLabel.
  ///
  /// In en, this message translates to:
  /// **'Name A-Z'**
  String get attachmentGallerySortNameAscLabel;

  /// No description provided for @attachmentGallerySortNameDescLabel.
  ///
  /// In en, this message translates to:
  /// **'Name Z-A'**
  String get attachmentGallerySortNameDescLabel;

  /// No description provided for @attachmentGallerySortSizeAscLabel.
  ///
  /// In en, this message translates to:
  /// **'Size small to large'**
  String get attachmentGallerySortSizeAscLabel;

  /// No description provided for @attachmentGallerySortSizeDescLabel.
  ///
  /// In en, this message translates to:
  /// **'Size large to small'**
  String get attachmentGallerySortSizeDescLabel;

  /// No description provided for @attachmentGalleryOnDeviceSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search on-device attachments'**
  String get attachmentGalleryOnDeviceSearchPlaceholder;

  /// No description provided for @chatOpenLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Open external link?'**
  String get chatOpenLinkTitle;

  /// No description provided for @chatOpenLinkMessage.
  ///
  /// In en, this message translates to:
  /// **'Open this address?\n{url}\n\nDestination: {host}'**
  String chatOpenLinkMessage(Object url, Object host);

  /// No description provided for @chatOpenLinkWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Check this address carefully before opening it:\n{url}\n\nDestination: {host}'**
  String chatOpenLinkWarningMessage(Object url, Object host);

  /// No description provided for @chatOpenLinkConfirm.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get chatOpenLinkConfirm;

  /// No description provided for @chatInvalidLink.
  ///
  /// In en, this message translates to:
  /// **'Invalid link: {url}'**
  String chatInvalidLink(Object url);

  /// No description provided for @chatUnableToOpenHost.
  ///
  /// In en, this message translates to:
  /// **'Unable to open {host}'**
  String chatUnableToOpenHost(Object host);

  /// No description provided for @chatSaveAsDraft.
  ///
  /// In en, this message translates to:
  /// **'Save as draft'**
  String get chatSaveAsDraft;

  /// No description provided for @chatDraftUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Drafts are unavailable right now.'**
  String get chatDraftUnavailable;

  /// No description provided for @chatDraftMissingContent.
  ///
  /// In en, this message translates to:
  /// **'Add a message, subject, or attachment before saving.'**
  String get chatDraftMissingContent;

  /// No description provided for @chatDraftSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to Drafts.'**
  String get chatDraftSaved;

  /// No description provided for @chatDraftSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save draft. Try again.'**
  String get chatDraftSaveFailed;

  /// No description provided for @chatInvitePermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to invite users to this room.'**
  String get chatInvitePermissionDenied;

  /// No description provided for @chatInviteDomainRestricted.
  ///
  /// In en, this message translates to:
  /// **'Invitations are limited to your account’s domain.'**
  String get chatInviteDomainRestricted;

  /// No description provided for @chatInviteAlreadyMember.
  ///
  /// In en, this message translates to:
  /// **'User is already a member.'**
  String get chatInviteAlreadyMember;

  /// No description provided for @chatInviteSent.
  ///
  /// In en, this message translates to:
  /// **'Invite sent.'**
  String get chatInviteSent;

  /// No description provided for @chatInviteSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send invite.'**
  String get chatInviteSendFailed;

  /// No description provided for @chatInviteRevoked.
  ///
  /// In en, this message translates to:
  /// **'Invite revoked'**
  String get chatInviteRevoked;

  /// No description provided for @chatInviteRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to revoke invite.'**
  String get chatInviteRevokeFailed;

  /// No description provided for @chatInviteJoinSuccess.
  ///
  /// In en, this message translates to:
  /// **'Joined room.'**
  String get chatInviteJoinSuccess;

  /// No description provided for @chatInviteJoinFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not join room.'**
  String get chatInviteJoinFailed;

  /// No description provided for @chatNicknameUpdated.
  ///
  /// In en, this message translates to:
  /// **'Nickname updated.'**
  String get chatNicknameUpdated;

  /// No description provided for @chatNicknameUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change nickname.'**
  String get chatNicknameUpdateFailed;

  /// No description provided for @chatLeaveRoomFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not leave room.'**
  String get chatLeaveRoomFailed;

  /// No description provided for @chatDestroyRoomFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not destroy room.'**
  String get chatDestroyRoomFailed;

  /// No description provided for @chatRoomAvatarPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to update the room avatar.'**
  String get chatRoomAvatarPermissionDenied;

  /// No description provided for @chatRoomAvatarUpdated.
  ///
  /// In en, this message translates to:
  /// **'Room avatar updated.'**
  String get chatRoomAvatarUpdated;

  /// No description provided for @chatRoomAvatarUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update room avatar.'**
  String get chatRoomAvatarUpdateFailed;

  /// No description provided for @chatPinPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to pin messages in this room.'**
  String get chatPinPermissionDenied;

  /// No description provided for @chatMessageSentAgain.
  ///
  /// In en, this message translates to:
  /// **'Message sent again.'**
  String get chatMessageSentAgain;

  /// No description provided for @chatMessageForwarded.
  ///
  /// In en, this message translates to:
  /// **'Message forwarded.'**
  String get chatMessageForwarded;

  /// No description provided for @chatMessageForwardFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to forward message.'**
  String get chatMessageForwardFailed;

  /// No description provided for @chatMessageAddedToFolder.
  ///
  /// In en, this message translates to:
  /// **'Message added to folder.'**
  String get chatMessageAddedToFolder;

  /// No description provided for @chatMessageAddToFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to add message to folder.'**
  String get chatMessageAddToFolderFailed;

  /// No description provided for @chatModerationRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested {action} for {nickname}.'**
  String chatModerationRequested(Object action, Object nickname);

  /// No description provided for @chatModerationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete that action. Check permissions or connectivity.'**
  String get chatModerationFailed;

  /// No description provided for @chatAttachmentInaccessible.
  ///
  /// In en, this message translates to:
  /// **'Selected file is not accessible.'**
  String get chatAttachmentInaccessible;

  /// No description provided for @chatAttachmentFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to attach file.'**
  String get chatAttachmentFailed;

  /// No description provided for @chatAttachmentView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get chatAttachmentView;

  /// No description provided for @chatAttachmentRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry upload'**
  String get chatAttachmentRetry;

  /// No description provided for @chatAttachmentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get chatAttachmentRemove;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @toastWhoopsTitle.
  ///
  /// In en, this message translates to:
  /// **'Whoops'**
  String get toastWhoopsTitle;

  /// No description provided for @toastHeadsUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Heads up'**
  String get toastHeadsUpTitle;

  /// No description provided for @toastAllSetTitle.
  ///
  /// In en, this message translates to:
  /// **'All set'**
  String get toastAllSetTitle;

  /// No description provided for @chatRoomMembers.
  ///
  /// In en, this message translates to:
  /// **'Room members'**
  String get chatRoomMembers;

  /// No description provided for @chatCloseSettings.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get chatCloseSettings;

  /// No description provided for @chatSettings.
  ///
  /// In en, this message translates to:
  /// **'Chat settings'**
  String get chatSettings;

  /// No description provided for @chatEmptySearch.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get chatEmptySearch;

  /// No description provided for @chatEmptyMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages'**
  String get chatEmptyMessages;

  /// No description provided for @chatNoMessagePreview.
  ///
  /// In en, this message translates to:
  /// **'No message preview'**
  String get chatNoMessagePreview;

  /// No description provided for @chatEmailLoadTimedOutEmptyMessages.
  ///
  /// In en, this message translates to:
  /// **'Email is taking longer than usual to load. Check your connection. If older mail is missing, use Import message history in Settings → Data.'**
  String get chatEmailLoadTimedOutEmptyMessages;

  /// No description provided for @chatComposerEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Send email message'**
  String get chatComposerEmailHint;

  /// No description provided for @chatComposerEmailWatermark.
  ///
  /// In en, this message translates to:
  /// **'Sent from Axichat'**
  String get chatComposerEmailWatermark;

  /// No description provided for @chatComposerDropFiles.
  ///
  /// In en, this message translates to:
  /// **'Drop files'**
  String get chatComposerDropFiles;

  /// No description provided for @chatTransportChoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose how to send'**
  String get chatTransportChoiceTitle;

  /// No description provided for @chatTransportChoiceMessage.
  ///
  /// In en, this message translates to:
  /// **'How do you want to send to {address}?'**
  String chatTransportChoiceMessage(Object address);

  /// No description provided for @chatTransportChoiceAxichatLabel.
  ///
  /// In en, this message translates to:
  /// **'Axichat'**
  String get chatTransportChoiceAxichatLabel;

  /// No description provided for @chatComposerMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get chatComposerMessageHint;

  /// No description provided for @chatComposerFromHint.
  ///
  /// In en, this message translates to:
  /// **'Sending from {address}'**
  String chatComposerFromHint(Object address);

  /// No description provided for @chatCrossAccountReplyUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Start a new message?'**
  String get chatCrossAccountReplyUnavailableTitle;

  /// No description provided for @chatCrossAccountReplyUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'This reply cannot keep reliable email threading when sent from the selected account. You can remove the quote and send it as a new message instead.'**
  String get chatCrossAccountReplyUnavailableMessage;

  /// No description provided for @chatCrossAccountReplyStartNew.
  ///
  /// In en, this message translates to:
  /// **'Start new message'**
  String get chatCrossAccountReplyStartNew;

  /// No description provided for @chatComposerEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Message cannot be empty.'**
  String get chatComposerEmptyMessage;

  /// No description provided for @chatComposerEmailUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Email sending is unavailable for this chat.'**
  String get chatComposerEmailUnavailable;

  /// No description provided for @chatComposerFileUploadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'File upload is not available on this server.'**
  String get chatComposerFileUploadUnavailable;

  /// No description provided for @chatComposerSelectRecipient.
  ///
  /// In en, this message translates to:
  /// **'Select at least one recipient.'**
  String get chatComposerSelectRecipient;

  /// No description provided for @chatComposerEmailRecipientUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Email is unavailable for one or more recipients.'**
  String get chatComposerEmailRecipientUnavailable;

  /// No description provided for @chatComposerEmailAttachmentRecipientRequired.
  ///
  /// In en, this message translates to:
  /// **'Add an email recipient to send attachments.'**
  String get chatComposerEmailAttachmentRecipientRequired;

  /// No description provided for @chatComposerDraftRecipientsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to resolve recipients for this draft.'**
  String get chatComposerDraftRecipientsUnavailable;

  /// No description provided for @chatComposerSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to send message. Please try again.'**
  String get chatComposerSendFailed;

  /// No description provided for @composerSendFailedTo.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t send to {names}.'**
  String composerSendFailedTo(String names);

  /// No description provided for @composerSendUnconfirmedFor.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t confirm the send to {names}.'**
  String composerSendUnconfirmedFor(String names);

  /// No description provided for @composerSendNotAttemptedFor.
  ///
  /// In en, this message translates to:
  /// **'Send not attempted for {names}.'**
  String composerSendNotAttemptedFor(String names);

  /// No description provided for @chatComposerPartialSendWarning.
  ///
  /// In en, this message translates to:
  /// **'Some content may already have been sent. Sending this draft again may create duplicates.'**
  String get chatComposerPartialSendWarning;

  /// No description provided for @chatComposerAttachmentBundleFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to bundle attachments. Please try again.'**
  String get chatComposerAttachmentBundleFailed;

  /// No description provided for @chatEmailOfflineRetryMessage.
  ///
  /// In en, this message translates to:
  /// **'Email is offline. Retry once sync recovers.'**
  String get chatEmailOfflineRetryMessage;

  /// No description provided for @chatEmailOfflineDraftsFallback.
  ///
  /// In en, this message translates to:
  /// **'Email is offline. Messages will be saved to Drafts until the connection returns.'**
  String get chatEmailOfflineDraftsFallback;

  /// No description provided for @chatEmailSyncRefreshing.
  ///
  /// In en, this message translates to:
  /// **'Email sync is refreshing...'**
  String get chatEmailSyncRefreshing;

  /// No description provided for @chatEmailSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Email sync failed. Please try again.'**
  String get chatEmailSyncFailed;

  /// No description provided for @chatReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get chatReadOnly;

  /// No description provided for @chatUnarchivePrompt.
  ///
  /// In en, this message translates to:
  /// **'Unarchive to send new messages.'**
  String get chatUnarchivePrompt;

  /// No description provided for @chatEmojiPicker.
  ///
  /// In en, this message translates to:
  /// **'Emoji picker'**
  String get chatEmojiPicker;

  /// No description provided for @emojiSkinTone.
  ///
  /// In en, this message translates to:
  /// **'Skin tone'**
  String get emojiSkinTone;

  /// No description provided for @emojiSkinToneAsShown.
  ///
  /// In en, this message translates to:
  /// **'As shown'**
  String get emojiSkinToneAsShown;

  /// No description provided for @emojiSkinToneLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get emojiSkinToneLight;

  /// No description provided for @emojiSkinToneMediumLight.
  ///
  /// In en, this message translates to:
  /// **'Medium light'**
  String get emojiSkinToneMediumLight;

  /// No description provided for @emojiSkinToneMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get emojiSkinToneMedium;

  /// No description provided for @emojiSkinToneMediumDark.
  ///
  /// In en, this message translates to:
  /// **'Medium dark'**
  String get emojiSkinToneMediumDark;

  /// No description provided for @emojiSkinToneDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get emojiSkinToneDark;

  /// No description provided for @emojiNoRecents.
  ///
  /// In en, this message translates to:
  /// **'No recent emoji'**
  String get emojiNoRecents;

  /// No description provided for @emojiCategoryRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get emojiCategoryRecent;

  /// No description provided for @emojiCategorySmileys.
  ///
  /// In en, this message translates to:
  /// **'Smileys and people'**
  String get emojiCategorySmileys;

  /// No description provided for @emojiCategoryAnimals.
  ///
  /// In en, this message translates to:
  /// **'Animals and nature'**
  String get emojiCategoryAnimals;

  /// No description provided for @emojiCategoryFoods.
  ///
  /// In en, this message translates to:
  /// **'Food and drink'**
  String get emojiCategoryFoods;

  /// No description provided for @emojiCategoryActivities.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get emojiCategoryActivities;

  /// No description provided for @emojiCategoryTravel.
  ///
  /// In en, this message translates to:
  /// **'Travel and places'**
  String get emojiCategoryTravel;

  /// No description provided for @emojiCategoryObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get emojiCategoryObjects;

  /// No description provided for @emojiCategorySymbols.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get emojiCategorySymbols;

  /// No description provided for @emojiCategoryFlags.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get emojiCategoryFlags;

  /// No description provided for @emojiBackspace.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get emojiBackspace;

  /// No description provided for @calendarLocationHistorySuggestion.
  ///
  /// In en, this message translates to:
  /// **'From your tasks'**
  String get calendarLocationHistorySuggestion;

  /// No description provided for @calendarLocationSuggestedSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get calendarLocationSuggestedSuggestion;

  /// No description provided for @chatShowingDirectOnly.
  ///
  /// In en, this message translates to:
  /// **'Showing direct messages only'**
  String get chatShowingDirectOnly;

  /// No description provided for @chatShowingAll.
  ///
  /// In en, this message translates to:
  /// **'Showing all messages'**
  String get chatShowingAll;

  /// No description provided for @chatMuteNotifications.
  ///
  /// In en, this message translates to:
  /// **'Mute notifications'**
  String get chatMuteNotifications;

  /// No description provided for @chatEnableNotifications.
  ///
  /// In en, this message translates to:
  /// **'Enable notifications'**
  String get chatEnableNotifications;

  /// No description provided for @chatMoveToInbox.
  ///
  /// In en, this message translates to:
  /// **'Move to inbox'**
  String get chatMoveToInbox;

  /// No description provided for @chatReportSpam.
  ///
  /// In en, this message translates to:
  /// **'Mark as spam'**
  String get chatReportSpam;

  /// No description provided for @chatInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get chatInvite;

  /// No description provided for @chatReactionsNone.
  ///
  /// In en, this message translates to:
  /// **'No reactions yet'**
  String get chatReactionsNone;

  /// No description provided for @chatReactionsPrompt.
  ///
  /// In en, this message translates to:
  /// **'Tap a reaction to add or remove yours'**
  String get chatReactionsPrompt;

  /// No description provided for @chatReactionsPick.
  ///
  /// In en, this message translates to:
  /// **'Pick an emoji to react'**
  String get chatReactionsPick;

  /// No description provided for @chatMucReferencePending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for room confirmation before replies, pins, and reactions are available.'**
  String get chatMucReferencePending;

  /// No description provided for @chatMucReferenceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Replies, pins, and reactions become available after the room confirms this message.'**
  String get chatMucReferenceUnavailable;

  /// No description provided for @chatActionReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get chatActionReply;

  /// No description provided for @chatActionForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get chatActionForward;

  /// No description provided for @chatActionResend.
  ///
  /// In en, this message translates to:
  /// **'Resend'**
  String get chatActionResend;

  /// No description provided for @chatActionSendAgain.
  ///
  /// In en, this message translates to:
  /// **'Send again...'**
  String get chatActionSendAgain;

  /// No description provided for @chatActionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get chatActionEdit;

  /// No description provided for @chatActionRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get chatActionRevoke;

  /// No description provided for @chatActionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get chatActionCopy;

  /// No description provided for @chatActionCopySubject.
  ///
  /// In en, this message translates to:
  /// **'Copy subject'**
  String get chatActionCopySubject;

  /// No description provided for @chatActionShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get chatActionShare;

  /// No description provided for @chatActionAddToCalendar.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar'**
  String get chatActionAddToCalendar;

  /// No description provided for @chatCalendarTaskCopyActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Copy to calendar'**
  String get chatCalendarTaskCopyActionLabel;

  /// No description provided for @chatCalendarTaskImportConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar?'**
  String get chatCalendarTaskImportConfirmTitle;

  /// No description provided for @chatCalendarTaskImportConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This task came from chat. Add it to your calendar to manage or edit it.'**
  String get chatCalendarTaskImportConfirmMessage;

  /// No description provided for @chatCalendarTaskImportConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar'**
  String get chatCalendarTaskImportConfirmLabel;

  /// No description provided for @chatCalendarTaskImportCancelLabel.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get chatCalendarTaskImportCancelLabel;

  /// No description provided for @chatCalendarTaskCopyUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar is unavailable.'**
  String get chatCalendarTaskCopyUnavailableMessage;

  /// No description provided for @chatCalendarTaskCopyAlreadyAddedMessage.
  ///
  /// In en, this message translates to:
  /// **'Task already added.'**
  String get chatCalendarTaskCopyAlreadyAddedMessage;

  /// No description provided for @chatCalendarTaskCopySuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Task copied.'**
  String get chatCalendarTaskCopySuccessMessage;

  /// No description provided for @chatActionDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get chatActionDetails;

  /// No description provided for @chatActionSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get chatActionSelect;

  /// No description provided for @chatActionReact.
  ///
  /// In en, this message translates to:
  /// **'React'**
  String get chatActionReact;

  /// No description provided for @chatContactRenameAction.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get chatContactRenameAction;

  /// No description provided for @chatContactEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit contact'**
  String get chatContactEditAction;

  /// No description provided for @chatContactRenameTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rename contact'**
  String get chatContactRenameTooltip;

  /// No description provided for @chatVerifiedServerAnnouncementTooltip.
  ///
  /// In en, this message translates to:
  /// **'Verified server announcement'**
  String get chatVerifiedServerAnnouncementTooltip;

  /// No description provided for @chatContactRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename contact'**
  String get chatContactRenameTitle;

  /// No description provided for @chatContactRenameDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose how this contact appears to you.'**
  String get chatContactRenameDescription;

  /// No description provided for @chatContactRenamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get chatContactRenamePlaceholder;

  /// No description provided for @chatContactRenameReset.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get chatContactRenameReset;

  /// No description provided for @chatContactRenameSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get chatContactRenameSave;

  /// No description provided for @chatContactRenameSuccess.
  ///
  /// In en, this message translates to:
  /// **'Display name updated'**
  String get chatContactRenameSuccess;

  /// No description provided for @chatContactRenameFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not rename contact'**
  String get chatContactRenameFailure;

  /// No description provided for @chatComposerSemantics.
  ///
  /// In en, this message translates to:
  /// **'Message input'**
  String get chatComposerSemantics;

  /// No description provided for @draftSaved.
  ///
  /// In en, this message translates to:
  /// **'Draft saved'**
  String get draftSaved;

  /// No description provided for @draftAutosaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get draftAutosaved;

  /// No description provided for @draftAutosaving.
  ///
  /// In en, this message translates to:
  /// **'Autosaving…'**
  String get draftAutosaving;

  /// No description provided for @draftAutosave.
  ///
  /// In en, this message translates to:
  /// **'Autosave'**
  String get draftAutosave;

  /// No description provided for @draftErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Whoops'**
  String get draftErrorTitle;

  /// No description provided for @settingsPaletteName.
  ///
  /// In en, this message translates to:
  /// **'{scheme, select, blue{Blue} gray{Gray} green{Green} neutral{Neutral} orange{Orange} red{Red} rose{Rose} slate{Slate} stone{Stone} violet{Violet} yellow{Yellow} zinc{Zinc} other{{scheme}}}'**
  String settingsPaletteName(String scheme);

  /// No description provided for @settingsPlanNameUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Plan name unavailable'**
  String get settingsPlanNameUnavailable;

  /// No description provided for @draftEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Empty draft'**
  String get draftEmptyTitle;

  /// No description provided for @settingsOverridesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 chat override} other{{count} chat overrides}}'**
  String settingsOverridesCount(int count);

  /// No description provided for @settingsSenderNameDefault.
  ///
  /// In en, this message translates to:
  /// **'Default sender name: {name}'**
  String settingsSenderNameDefault(String name);

  /// No description provided for @chatEncryptionSummary.
  ///
  /// In en, this message translates to:
  /// **'Encrypt message text and files with OMEMO.'**
  String get chatEncryptionSummary;

  /// No description provided for @emailRecipientRulesIntro.
  ///
  /// In en, this message translates to:
  /// **'Group incoming email by its From, To, or Cc address.'**
  String get emailRecipientRulesIntro;

  /// No description provided for @draftNoRecipients.
  ///
  /// In en, this message translates to:
  /// **'No recipients'**
  String get draftNoRecipients;

  /// No description provided for @draftSeparateEmails.
  ///
  /// In en, this message translates to:
  /// **'Each recipient gets a separate email.'**
  String get draftSeparateEmails;

  /// No description provided for @draftSeparateEmailsMixed.
  ///
  /// In en, this message translates to:
  /// **'Email recipients get separate emails.'**
  String get draftSeparateEmailsMixed;

  /// No description provided for @draftSubjectSemantics.
  ///
  /// In en, this message translates to:
  /// **'Email subject'**
  String get draftSubjectSemantics;

  /// No description provided for @draftSubjectHintOptional.
  ///
  /// In en, this message translates to:
  /// **'Subject (optional)'**
  String get draftSubjectHintOptional;

  /// No description provided for @draftMessageSemantics.
  ///
  /// In en, this message translates to:
  /// **'Message body'**
  String get draftMessageSemantics;

  /// No description provided for @draftMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get draftMessageHint;

  /// No description provided for @draftSendingStatus.
  ///
  /// In en, this message translates to:
  /// **'Sending...'**
  String get draftSendingStatus;

  /// No description provided for @draftSendingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get draftSendingEllipsis;

  /// No description provided for @draftSend.
  ///
  /// In en, this message translates to:
  /// **'Send draft'**
  String get draftSend;

  /// No description provided for @emailSendConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Review email before sending'**
  String get emailSendConfirmTitle;

  /// No description provided for @emailSendConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Confirm the recipients and body below before sending.'**
  String get emailSendConfirmMessage;

  /// No description provided for @emailSendConfirmRecipientsLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipients'**
  String get emailSendConfirmRecipientsLabel;

  /// No description provided for @emailSendConfirmBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get emailSendConfirmBodyLabel;

  /// No description provided for @emailSendConfirmEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'(No body)'**
  String get emailSendConfirmEmptyBody;

  /// No description provided for @emailSendConfirmDontShowAgain.
  ///
  /// In en, this message translates to:
  /// **'Don\'t show this again'**
  String get emailSendConfirmDontShowAgain;

  /// No description provided for @draftDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get draftDiscard;

  /// No description provided for @draftGoBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get draftGoBack;

  /// No description provided for @conversationSendingAccount.
  ///
  /// In en, this message translates to:
  /// **'Sending account'**
  String get conversationSendingAccount;

  /// No description provided for @conversationChooseAccount.
  ///
  /// In en, this message translates to:
  /// **'Choose sending account'**
  String get conversationChooseAccount;

  /// No description provided for @conversationOpenWith.
  ///
  /// In en, this message translates to:
  /// **'Open with'**
  String get conversationOpenWith;

  /// No description provided for @conversationAccountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account unavailable'**
  String get conversationAccountUnavailable;

  /// No description provided for @conversationPrincipalOnly.
  ///
  /// In en, this message translates to:
  /// **'This action is available only through {account}. Linked accounts are not supported.'**
  String conversationPrincipalOnly(String account);

  /// No description provided for @chatSettingsSafety.
  ///
  /// In en, this message translates to:
  /// **'Safety'**
  String get chatSettingsSafety;

  /// No description provided for @draftSave.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get draftSave;

  /// No description provided for @recipientOpenGroupChat.
  ///
  /// In en, this message translates to:
  /// **'Open the group chat to send a message there.'**
  String get recipientOpenGroupChat;

  /// No description provided for @draftGroupUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Saving drafts isn’t available for group chats.'**
  String get draftGroupUnsupported;

  /// No description provided for @draftDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate draft'**
  String get draftDuplicate;

  /// No description provided for @draftDuplicated.
  ///
  /// In en, this message translates to:
  /// **'Draft duplicated.'**
  String get draftDuplicated;

  /// No description provided for @draftDuplicateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to duplicate draft.'**
  String get draftDuplicateFailed;

  /// No description provided for @draftUnsavedChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get draftUnsavedChangesTitle;

  /// No description provided for @draftAttachmentInaccessible.
  ///
  /// In en, this message translates to:
  /// **'Selected file is not accessible.'**
  String get draftAttachmentInaccessible;

  /// No description provided for @draftAttachmentFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to attach file.'**
  String get draftAttachmentFailed;

  /// No description provided for @draftDiscarded.
  ///
  /// In en, this message translates to:
  /// **'Draft discarded.'**
  String get draftDiscarded;

  /// No description provided for @draftDiscardFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to discard draft. Try again.'**
  String get draftDiscardFailed;

  /// No description provided for @draftSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send draft.'**
  String get draftSendFailed;

  /// No description provided for @draftSendInProgress.
  ///
  /// In en, this message translates to:
  /// **'This draft is still sending. Wait for the current send to finish before reopening or changing it.'**
  String get draftSendInProgress;

  /// No description provided for @draftConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which draft to keep'**
  String get draftConflictTitle;

  /// No description provided for @draftConflictDescription.
  ///
  /// In en, this message translates to:
  /// **'This draft changed on more than one device. Choose one complete version. Versions will not be merged.'**
  String get draftConflictDescription;

  /// No description provided for @draftConflictDiscardedVersion.
  ///
  /// In en, this message translates to:
  /// **'Discarded draft'**
  String get draftConflictDiscardedVersion;

  /// No description provided for @draftConflictSentVersion.
  ///
  /// In en, this message translates to:
  /// **'Sent draft'**
  String get draftConflictSentVersion;

  /// No description provided for @draftConflictKeepVersion.
  ///
  /// In en, this message translates to:
  /// **'Keep this version'**
  String get draftConflictKeepVersion;

  /// No description provided for @draftConflictChanged.
  ///
  /// In en, this message translates to:
  /// **'The conflict changed. Review the latest versions.'**
  String get draftConflictChanged;

  /// No description provided for @draftConflictUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The draft conflict is unavailable. Try again.'**
  String get draftConflictUnavailable;

  /// No description provided for @draftConflictSendBlocked.
  ///
  /// In en, this message translates to:
  /// **'Reopen this draft to review it before sending.'**
  String get draftConflictSendBlocked;

  /// No description provided for @draftSyncPayloadTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Too large to sync'**
  String get draftSyncPayloadTooLarge;

  /// No description provided for @draftSyncAttachmentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Attachment unavailable'**
  String get draftSyncAttachmentUnavailable;

  /// No description provided for @messageXmppContentTooLong.
  ///
  /// In en, this message translates to:
  /// **'This message is too large to send through XMPP. Shorten the message or quoted content.'**
  String get messageXmppContentTooLong;

  /// No description provided for @messageEmailSubjectTooLong.
  ///
  /// In en, this message translates to:
  /// **'The email subject is too long. Shorten it before sending.'**
  String get messageEmailSubjectTooLong;

  /// No description provided for @messageReactionLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You have reached this message’s reaction limit. Remove one of your reactions before adding another.'**
  String get messageReactionLimitReached;

  /// No description provided for @draftSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t sync'**
  String get draftSyncFailed;

  /// No description provided for @draftLastModified.
  ///
  /// In en, this message translates to:
  /// **'Last modified: {timestamp}'**
  String draftLastModified(String timestamp);

  /// No description provided for @draftSyncCloseBeforeRetry.
  ///
  /// In en, this message translates to:
  /// **'Close this draft, then retry sync.'**
  String get draftSyncCloseBeforeRetry;

  /// No description provided for @draftSyncRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Draft sync could not be retried.'**
  String get draftSyncRetryFailed;

  /// No description provided for @draftSearchOlder.
  ///
  /// In en, this message translates to:
  /// **'Search older drafts'**
  String get draftSearchOlder;

  /// No description provided for @draftLoadOlder.
  ///
  /// In en, this message translates to:
  /// **'Load older drafts'**
  String get draftLoadOlder;

  /// No description provided for @draftHistoryPageChecked.
  ///
  /// In en, this message translates to:
  /// **'Older drafts checked'**
  String get draftHistoryPageChecked;

  /// No description provided for @draftHistoryCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'No more drafts found'**
  String get draftHistoryCheckAgain;

  /// No description provided for @draftHistoryLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load older drafts'**
  String get draftHistoryLoadFailed;

  /// No description provided for @draftRefreshIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some draft updates haven’t loaded yet.'**
  String get draftRefreshIncomplete;

  /// No description provided for @draftHistoryReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load older drafts.'**
  String get draftHistoryReconnect;

  /// No description provided for @draftHistoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Draft history is unavailable for this account.'**
  String get draftHistoryUnavailable;

  /// No description provided for @emailSubmissionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Axichat couldn’t confirm whether this email was sent. Sending it again could create a duplicate.'**
  String get emailSubmissionUnknown;

  /// No description provided for @emailSubmissionLocalRecordFailed.
  ///
  /// In en, this message translates to:
  /// **'The email was accepted for sending, but Axichat couldn’t save its status on this device.'**
  String get emailSubmissionLocalRecordFailed;

  /// No description provided for @draftOpen.
  ///
  /// In en, this message translates to:
  /// **'Open draft'**
  String get draftOpen;

  /// No description provided for @draftPartialSendNotice.
  ///
  /// In en, this message translates to:
  /// **'Some content may already have been sent. Sending this draft again may create duplicates.'**
  String get draftPartialSendNotice;

  /// No description provided for @draftSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get draftSent;

  /// No description provided for @draftSentClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Sent, but the saved draft could not be cleared. Discard it before composing again.'**
  String get draftSentClearFailed;

  /// No description provided for @draftValidationNoContent.
  ///
  /// In en, this message translates to:
  /// **'Add a subject, message, or attachment'**
  String get draftValidationNoContent;

  /// No description provided for @draftFileMissing.
  ///
  /// In en, this message translates to:
  /// **'File no longer exists at {path}.'**
  String draftFileMissing(Object path);

  /// No description provided for @draftAttachmentPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get draftAttachmentPreview;

  /// No description provided for @draftRemoveAttachment.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get draftRemoveAttachment;

  /// No description provided for @draftNoAttachments.
  ///
  /// In en, this message translates to:
  /// **'No attachments yet'**
  String get draftNoAttachments;

  /// No description provided for @draftAttachmentsLabel.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get draftAttachmentsLabel;

  /// No description provided for @draftAddAttachment.
  ///
  /// In en, this message translates to:
  /// **'Add attachment'**
  String get draftAddAttachment;

  /// No description provided for @draftTaskDue.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String draftTaskDue(Object date);

  /// No description provided for @draftTaskNoSchedule.
  ///
  /// In en, this message translates to:
  /// **'No schedule'**
  String get draftTaskNoSchedule;

  /// No description provided for @draftTaskUntitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled task'**
  String get draftTaskUntitled;

  /// No description provided for @chatBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get chatBack;

  /// No description provided for @chatErrorLabel.
  ///
  /// In en, this message translates to:
  /// **'Error!'**
  String get chatErrorLabel;

  /// No description provided for @chatSelfTitle.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get chatSelfTitle;

  /// No description provided for @chatSenderYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get chatSenderYou;

  /// No description provided for @chatInviteAlreadyInRoom.
  ///
  /// In en, this message translates to:
  /// **'Already in this room.'**
  String get chatInviteAlreadyInRoom;

  /// No description provided for @chatInviteWrongAccount.
  ///
  /// In en, this message translates to:
  /// **'Invite is not for this account.'**
  String get chatInviteWrongAccount;

  /// No description provided for @chatShareNoText.
  ///
  /// In en, this message translates to:
  /// **'Message has no text to share'**
  String get chatShareNoText;

  /// No description provided for @chatShareFallbackSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat message'**
  String get chatShareFallbackSubject;

  /// No description provided for @chatShareSubjectPrefix.
  ///
  /// In en, this message translates to:
  /// **'Shared from {chatTitle}'**
  String chatShareSubjectPrefix(Object chatTitle);

  /// No description provided for @chatCalendarNoText.
  ///
  /// In en, this message translates to:
  /// **'Message has no text to add to calendar'**
  String get chatCalendarNoText;

  /// No description provided for @chatCalendarUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Calendar is unavailable right now'**
  String get chatCalendarUnavailable;

  /// No description provided for @chatCopyNoText.
  ///
  /// In en, this message translates to:
  /// **'Selected messages have no text to copy'**
  String get chatCopyNoText;

  /// No description provided for @chatCopySuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get chatCopySuccessMessage;

  /// No description provided for @chatShareSelectedNoText.
  ///
  /// In en, this message translates to:
  /// **'Selected messages have no text to share'**
  String get chatShareSelectedNoText;

  /// No description provided for @chatForwardInviteForbidden.
  ///
  /// In en, this message translates to:
  /// **'Invites cannot be forwarded.'**
  String get chatForwardInviteForbidden;

  /// No description provided for @chatForwardedMessageHeader.
  ///
  /// In en, this message translates to:
  /// **'Forwarded message'**
  String get chatForwardedMessageHeader;

  /// No description provided for @chatForwardedFromLabel.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get chatForwardedFromLabel;

  /// No description provided for @chatForwardedDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get chatForwardedDateLabel;

  /// No description provided for @chatForwardedSubjectLabel.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get chatForwardedSubjectLabel;

  /// No description provided for @chatAddToCalendarNoText.
  ///
  /// In en, this message translates to:
  /// **'Selected messages have no text to add to calendar'**
  String get chatAddToCalendarNoText;

  /// No description provided for @chatComposerAttachmentWarning.
  ///
  /// In en, this message translates to:
  /// **'Large attachments are sent separately to each recipient and may take longer to deliver.'**
  String get chatComposerAttachmentWarning;

  /// No description provided for @chatFanOutRecipientLabel.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {recipient} other {recipients}}'**
  String chatFanOutRecipientLabel(int count);

  /// No description provided for @chatFanOutFailureWithSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject \"{subject}\" failed to send to {count} {recipientLabel}.'**
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  );

  /// No description provided for @chatFanOutFailure.
  ///
  /// In en, this message translates to:
  /// **'Failed to send to {count} {recipientLabel}.'**
  String chatFanOutFailure(int count, Object recipientLabel);

  /// No description provided for @chatFanOutRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get chatFanOutRetry;

  /// No description provided for @chatSubjectSemantics.
  ///
  /// In en, this message translates to:
  /// **'Email subject'**
  String get chatSubjectSemantics;

  /// No description provided for @chatSubjectHint.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get chatSubjectHint;

  /// No description provided for @chatCollapseLongEmails.
  ///
  /// In en, this message translates to:
  /// **'Collapse long emails'**
  String get chatCollapseLongEmails;

  /// No description provided for @chatExpandLongEmails.
  ///
  /// In en, this message translates to:
  /// **'Expand long emails'**
  String get chatExpandLongEmails;

  /// No description provided for @chatAttachmentTooltip.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get chatAttachmentTooltip;

  /// No description provided for @chatImportantMessagesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Important messages'**
  String get chatImportantMessagesTooltip;

  /// No description provided for @chatPinnedMessagesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pinned messages'**
  String get chatPinnedMessagesTooltip;

  /// No description provided for @chatPinnedMessagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Pinned messages'**
  String get chatPinnedMessagesTitle;

  /// No description provided for @chatAddMessageToFolder.
  ///
  /// In en, this message translates to:
  /// **'Add to folder...'**
  String get chatAddMessageToFolder;

  /// No description provided for @chatPinMessage.
  ///
  /// In en, this message translates to:
  /// **'Pin message'**
  String get chatPinMessage;

  /// No description provided for @chatUnpinMessage.
  ///
  /// In en, this message translates to:
  /// **'Unpin message'**
  String get chatUnpinMessage;

  /// No description provided for @chatPinMessageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This message cannot be pinned yet.'**
  String get chatPinMessageUnavailable;

  /// No description provided for @chatMessageAlreadyPinned.
  ///
  /// In en, this message translates to:
  /// **'Already pinned.'**
  String get chatMessageAlreadyPinned;

  /// No description provided for @chatMessagePinned.
  ///
  /// In en, this message translates to:
  /// **'Message pinned.'**
  String get chatMessagePinned;

  /// No description provided for @chatMessageUnpinned.
  ///
  /// In en, this message translates to:
  /// **'Message unpinned.'**
  String get chatMessageUnpinned;

  /// No description provided for @chatPinnedEmptyState.
  ///
  /// In en, this message translates to:
  /// **'No pinned messages yet.'**
  String get chatPinnedEmptyState;

  /// No description provided for @chatPinnedLoadFailure.
  ///
  /// In en, this message translates to:
  /// **'Pinned messages failed to load.'**
  String get chatPinnedLoadFailure;

  /// No description provided for @chatPinnedMissingMessage.
  ///
  /// In en, this message translates to:
  /// **'Pinned message is unavailable.'**
  String get chatPinnedMissingMessage;

  /// No description provided for @chatPinnedNoticeBanner.
  ///
  /// In en, this message translates to:
  /// **'New pinned message'**
  String get chatPinnedNoticeBanner;

  /// No description provided for @importantMessagesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No important messages yet'**
  String get importantMessagesEmpty;

  /// No description provided for @chatSendMessageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get chatSendMessageTooltip;

  /// No description provided for @chatBlockAction.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get chatBlockAction;

  /// No description provided for @chatReactionMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get chatReactionMore;

  /// No description provided for @chatQuotedNoContent.
  ///
  /// In en, this message translates to:
  /// **'(no content)'**
  String get chatQuotedNoContent;

  /// No description provided for @chatReplyingTo.
  ///
  /// In en, this message translates to:
  /// **'RE:'**
  String get chatReplyingTo;

  /// No description provided for @chatReplyingToComposer.
  ///
  /// In en, this message translates to:
  /// **'Replying to...'**
  String get chatReplyingToComposer;

  /// No description provided for @chatForwardPrefix.
  ///
  /// In en, this message translates to:
  /// **'FWD:'**
  String get chatForwardPrefix;

  /// No description provided for @chatCancelReply.
  ///
  /// In en, this message translates to:
  /// **'Cancel reply'**
  String get chatCancelReply;

  /// No description provided for @chatMessageRetracted.
  ///
  /// In en, this message translates to:
  /// **'(retracted)'**
  String get chatMessageRetracted;

  /// No description provided for @chatMessageEdited.
  ///
  /// In en, this message translates to:
  /// **'(edited)'**
  String get chatMessageEdited;

  /// No description provided for @chatGuestAttachmentsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Attachments are disabled in preview.'**
  String get chatGuestAttachmentsDisabled;

  /// No description provided for @chatGuestSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Guest preview • Stored locally'**
  String get chatGuestSubtitle;

  /// No description provided for @recipientsOverflowMore.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {+1 more} other {+{count} more}}'**
  String recipientsOverflowMore(int count);

  /// No description provided for @recipientsCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get recipientsCollapse;

  /// No description provided for @recipientsSemantics.
  ///
  /// In en, this message translates to:
  /// **'Recipients {count}, {state}'**
  String recipientsSemantics(int count, Object state);

  /// No description provided for @recipientsStateCollapsed.
  ///
  /// In en, this message translates to:
  /// **'collapsed'**
  String get recipientsStateCollapsed;

  /// No description provided for @recipientsStateExpanded.
  ///
  /// In en, this message translates to:
  /// **'expanded'**
  String get recipientsStateExpanded;

  /// No description provided for @recipientsHintExpand.
  ///
  /// In en, this message translates to:
  /// **'Press to expand'**
  String get recipientsHintExpand;

  /// No description provided for @recipientsHintCollapse.
  ///
  /// In en, this message translates to:
  /// **'Press to collapse'**
  String get recipientsHintCollapse;

  /// No description provided for @recipientsHeaderTitle.
  ///
  /// In en, this message translates to:
  /// **'Send to...'**
  String get recipientsHeaderTitle;

  /// No description provided for @recipientsFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipient'**
  String get recipientsFallbackLabel;

  /// No description provided for @recipientsAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add...'**
  String get recipientsAddHint;

  /// No description provided for @recipientsRemoveLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove {recipient}'**
  String recipientsRemoveLabel(String recipient);

  /// No description provided for @chatGuestScriptWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Axichat: chat, email, and calendar in one place.'**
  String get chatGuestScriptWelcome;

  /// No description provided for @chatGuestScriptExternalQuestion.
  ///
  /// In en, this message translates to:
  /// **'Looks clean. Can I message people who aren\'t on Axichat?'**
  String get chatGuestScriptExternalQuestion;

  /// No description provided for @chatGuestScriptExternalAnswer.
  ///
  /// In en, this message translates to:
  /// **'Yep: send chat-formatted email to Gmail, Outlook, Tuta, and more. If both of you use Axichat you also get groupchats, reactions, delivery receipts, and more.'**
  String get chatGuestScriptExternalAnswer;

  /// No description provided for @chatGuestScriptOfflineQuestion.
  ///
  /// In en, this message translates to:
  /// **'Does it work offline or in guest mode?'**
  String get chatGuestScriptOfflineQuestion;

  /// No description provided for @chatGuestScriptOfflineAnswer.
  ///
  /// In en, this message translates to:
  /// **'Yes: offline functionality is built in, and the calendar even works in Guest Mode without an account or internet.'**
  String get chatGuestScriptOfflineAnswer;

  /// No description provided for @chatGuestScriptKeepUpQuestion.
  ///
  /// In en, this message translates to:
  /// **'How does it help me keep up with everything?'**
  String get chatGuestScriptKeepUpQuestion;

  /// No description provided for @chatGuestScriptKeepUpAnswer.
  ///
  /// In en, this message translates to:
  /// **'Our calendar provides explicit scheduling, Eisenhower Matrix triage, drag-and-drop, and reminders so you can focus on what matters.'**
  String get chatGuestScriptKeepUpAnswer;

  /// No description provided for @chatGuestScriptBubbleTip.
  ///
  /// In en, this message translates to:
  /// **'Press a message bubble to open options like forwarding, replying, and reacting.'**
  String get chatGuestScriptBubbleTip;

  /// No description provided for @calendarAddTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Add task'**
  String get calendarAddTaskTitle;

  /// No description provided for @calendarTaskNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Task name *'**
  String get calendarTaskNameRequired;

  /// No description provided for @calendarTaskNameHint.
  ///
  /// In en, this message translates to:
  /// **'Task name'**
  String get calendarTaskNameHint;

  /// No description provided for @calendarDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get calendarDescriptionHint;

  /// No description provided for @calendarLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Location (optional)'**
  String get calendarLocationHint;

  /// No description provided for @calendarScheduleLabel.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get calendarScheduleLabel;

  /// No description provided for @calendarDeadlineLabel.
  ///
  /// In en, this message translates to:
  /// **'Deadline'**
  String get calendarDeadlineLabel;

  /// No description provided for @calendarInlineReminderDeadlineRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a deadline and time.'**
  String get calendarInlineReminderDeadlineRequired;

  /// No description provided for @calendarRepeatLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get calendarRepeatLabel;

  /// No description provided for @calendarCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get calendarCancel;

  /// No description provided for @calendarAddTaskAction.
  ///
  /// In en, this message translates to:
  /// **'Add Task'**
  String get calendarAddTaskAction;

  /// No description provided for @calendarSelectionMode.
  ///
  /// In en, this message translates to:
  /// **'Selection mode'**
  String get calendarSelectionMode;

  /// No description provided for @calendarExit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get calendarExit;

  /// No description provided for @calendarTasksSelected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {# task selected} other {# tasks selected}}'**
  String calendarTasksSelected(int count);

  /// No description provided for @calendarActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get calendarActions;

  /// No description provided for @calendarSetPriority.
  ///
  /// In en, this message translates to:
  /// **'Set priority'**
  String get calendarSetPriority;

  /// No description provided for @calendarClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear Selection'**
  String get calendarClearSelection;

  /// No description provided for @calendarExportSelected.
  ///
  /// In en, this message translates to:
  /// **'Export selected'**
  String get calendarExportSelected;

  /// No description provided for @calendarDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected'**
  String get calendarDeleteSelected;

  /// No description provided for @calendarBatchEdit.
  ///
  /// In en, this message translates to:
  /// **'Batch edit'**
  String get calendarBatchEdit;

  /// No description provided for @calendarBatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get calendarBatchTitle;

  /// No description provided for @calendarBatchTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Set title for selected tasks'**
  String get calendarBatchTitleHint;

  /// No description provided for @calendarBatchDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get calendarBatchDescription;

  /// No description provided for @calendarBatchDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Set description (leave blank to clear)'**
  String get calendarBatchDescriptionHint;

  /// No description provided for @calendarBatchLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get calendarBatchLocation;

  /// No description provided for @calendarBatchLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Set location (leave blank to clear)'**
  String get calendarBatchLocationHint;

  /// No description provided for @calendarApplyChanges.
  ///
  /// In en, this message translates to:
  /// **'Apply changes'**
  String get calendarApplyChanges;

  /// No description provided for @calendarAdjustTime.
  ///
  /// In en, this message translates to:
  /// **'Adjust time'**
  String get calendarAdjustTime;

  /// No description provided for @calendarSelectionRequired.
  ///
  /// In en, this message translates to:
  /// **'Select tasks before applying changes.'**
  String get calendarSelectionRequired;

  /// No description provided for @calendarSelectionNone.
  ///
  /// In en, this message translates to:
  /// **'Select tasks to export first.'**
  String get calendarSelectionNone;

  /// No description provided for @calendarSelectionChangesApplied.
  ///
  /// In en, this message translates to:
  /// **'Changes applied to selected tasks.'**
  String get calendarSelectionChangesApplied;

  /// No description provided for @calendarSelectionNoPending.
  ///
  /// In en, this message translates to:
  /// **'No pending changes to apply.'**
  String get calendarSelectionNoPending;

  /// No description provided for @calendarSelectionTitleBlank.
  ///
  /// In en, this message translates to:
  /// **'Title cannot be blank.'**
  String get calendarSelectionTitleBlank;

  /// No description provided for @calendarSelectionUnsavedChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending selection changes'**
  String get calendarSelectionUnsavedChangesTitle;

  /// No description provided for @calendarSelectionUnsavedChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'Apply changes before leaving selection mode?'**
  String get calendarSelectionUnsavedChangesMessage;

  /// No description provided for @calendarSelectionDiscardChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get calendarSelectionDiscardChanges;

  /// No description provided for @calendarExportReady.
  ///
  /// In en, this message translates to:
  /// **'Export saved.'**
  String get calendarExportReady;

  /// No description provided for @calendarExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export selected tasks: {error}'**
  String calendarExportFailed(Object error);

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonGoBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get commonGoBack;

  /// No description provided for @authVerifyPasswordAction.
  ///
  /// In en, this message translates to:
  /// **'Verify password'**
  String get authVerifyPasswordAction;

  /// No description provided for @emailEncryptionEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Enable encryption'**
  String get emailEncryptionEnableAction;

  /// No description provided for @emailEncryptionChooseKeyAction.
  ///
  /// In en, this message translates to:
  /// **'Choose key setup'**
  String get emailEncryptionChooseKeyAction;

  /// No description provided for @composeTitle.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get composeTitle;

  /// No description provided for @draftComposeMessage.
  ///
  /// In en, this message translates to:
  /// **'Compose a message'**
  String get draftComposeMessage;

  /// No description provided for @draftCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get draftCompose;

  /// No description provided for @draftNewMessage.
  ///
  /// In en, this message translates to:
  /// **'New message'**
  String get draftNewMessage;

  /// No description provided for @draftRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get draftRestore;

  /// No description provided for @draftRestoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore from draft'**
  String get draftRestoreAction;

  /// No description provided for @draftForwardConvertAction.
  ///
  /// In en, this message translates to:
  /// **'Edit as plain text'**
  String get draftForwardConvertAction;

  /// No description provided for @draftForwardRemoveText.
  ///
  /// In en, this message translates to:
  /// **'Remove forwarded text'**
  String get draftForwardRemoveText;

  /// No description provided for @draftMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get draftMinimize;

  /// No description provided for @draftUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get draftUndo;

  /// No description provided for @draftRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get draftRedo;

  /// No description provided for @draftExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get draftExpand;

  /// No description provided for @draftExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit fullscreen'**
  String get draftExitFullscreen;

  /// No description provided for @draftCloseComposer.
  ///
  /// In en, this message translates to:
  /// **'Close composer'**
  String get draftCloseComposer;

  /// No description provided for @draftsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No drafts yet'**
  String get draftsEmpty;

  /// No description provided for @draftsEmptyWithAttachments.
  ///
  /// In en, this message translates to:
  /// **'No drafts with attachments'**
  String get draftsEmptyWithAttachments;

  /// No description provided for @draftsDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete draft?'**
  String get draftsDeleteConfirm;

  /// No description provided for @draftNoSubject.
  ///
  /// In en, this message translates to:
  /// **'(no subject)'**
  String get draftNoSubject;

  /// No description provided for @draftRecipientCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {1 recipient} other {{count} recipients}}'**
  String draftRecipientCount(num count);

  /// No description provided for @authCreatingAccount.
  ///
  /// In en, this message translates to:
  /// **'Creating your account…'**
  String get authCreatingAccount;

  /// No description provided for @authSecuringLogin.
  ///
  /// In en, this message translates to:
  /// **'Securing your login…'**
  String get authSecuringLogin;

  /// No description provided for @authLoggingIn.
  ///
  /// In en, this message translates to:
  /// **'Logging you in…'**
  String get authLoggingIn;

  /// No description provided for @authCancelLogin.
  ///
  /// In en, this message translates to:
  /// **'Cancel login'**
  String get authCancelLogin;

  /// No description provided for @authToggleSignup.
  ///
  /// In en, this message translates to:
  /// **'New? Sign up'**
  String get authToggleSignup;

  /// No description provided for @authToggleLogin.
  ///
  /// In en, this message translates to:
  /// **'Already registered? Log in'**
  String get authToggleLogin;

  /// No description provided for @authGuestCalendarCta.
  ///
  /// In en, this message translates to:
  /// **'Guest calendar'**
  String get authGuestCalendarCta;

  /// No description provided for @authLogin.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get authLogin;

  /// No description provided for @authRememberMeLabel.
  ///
  /// In en, this message translates to:
  /// **'Remember me on this device'**
  String get authRememberMeLabel;

  /// No description provided for @authSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get authSignUp;

  /// No description provided for @authToggleSelected.
  ///
  /// In en, this message translates to:
  /// **'Current selection'**
  String get authToggleSelected;

  /// No description provided for @authToggleSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Activate to select {label}'**
  String authToggleSelectHint(Object label);

  /// No description provided for @authUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get authUsername;

  /// No description provided for @authUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a username'**
  String get authUsernameRequired;

  /// No description provided for @authUsernameRules.
  ///
  /// In en, this message translates to:
  /// **'Use 4–20 characters. Start with a lowercase letter (a–z), then use lowercase letters, numbers (0–9), periods, underscores, or hyphens.'**
  String get authUsernameRules;

  /// No description provided for @authUsernameCaseInsensitive.
  ///
  /// In en, this message translates to:
  /// **'Use lowercase letters.'**
  String get authUsernameCaseInsensitive;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authPasswordConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authPasswordConfirm;

  /// No description provided for @authPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a password'**
  String get authPasswordRequired;

  /// No description provided for @authPasswordMaxLength.
  ///
  /// In en, this message translates to:
  /// **'Must be {max} characters or fewer'**
  String authPasswordMaxLength(Object max);

  /// No description provided for @authPasswordsMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match'**
  String get authPasswordsMismatch;

  /// No description provided for @authPasswordPending.
  ///
  /// In en, this message translates to:
  /// **'Checking password safety'**
  String get authPasswordPending;

  /// No description provided for @authPasswordStrength.
  ///
  /// In en, this message translates to:
  /// **'Password strength'**
  String get authPasswordStrength;

  /// No description provided for @authPasswordBreached.
  ///
  /// In en, this message translates to:
  /// **'This password has appeared in a data breach.'**
  String get authPasswordBreached;

  /// No description provided for @authPasswordSafetyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Password safety could not be checked.'**
  String get authPasswordSafetyUnavailable;

  /// No description provided for @authPasswordStrengthNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get authPasswordStrengthNone;

  /// No description provided for @authPasswordStrengthWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get authPasswordStrengthWeak;

  /// No description provided for @authPasswordStrengthMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get authPasswordStrengthMedium;

  /// No description provided for @authPasswordStrengthStronger.
  ///
  /// In en, this message translates to:
  /// **'Stronger'**
  String get authPasswordStrengthStronger;

  /// No description provided for @authPasswordRiskAcknowledgement.
  ///
  /// In en, this message translates to:
  /// **'I understand the risk'**
  String get authPasswordRiskAcknowledgement;

  /// No description provided for @authPasswordRiskError.
  ///
  /// In en, this message translates to:
  /// **'Check the box above to continue.'**
  String get authPasswordRiskError;

  /// No description provided for @authPasswordRiskAllowBreach.
  ///
  /// In en, this message translates to:
  /// **'Allow this password even though it appeared in a breach.'**
  String get authPasswordRiskAllowBreach;

  /// No description provided for @authPasswordRiskAllowWeak.
  ///
  /// In en, this message translates to:
  /// **'Allow this password even though it is considered weak.'**
  String get authPasswordRiskAllowWeak;

  /// No description provided for @authPasswordRiskAllowUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Allow this password even though its breach status could not be checked.'**
  String get authPasswordRiskAllowUnavailable;

  /// No description provided for @authSignupPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for signup'**
  String get authSignupPending;

  /// No description provided for @authLoginPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for login'**
  String get authLoginPending;

  /// No description provided for @authSignupWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Axichat'**
  String get authSignupWelcomeTitle;

  /// No description provided for @authSignupWelcomeMessage.
  ///
  /// In en, this message translates to:
  /// **'Welcome to the next evolution of messaging and email.\n\nAxichat is currently under the radar, so storage limits are low, and messages are only retained on the server for 31 days. Limits will be expanded over time. Please report bugs at https://github.com/axichat/axichat/issues.\n\nMany features are available by tapping message bubbles. Try tapping this one.\n\nFor reliable message delivery, we recommend turning on background notifications in the Settings screen.'**
  String get authSignupWelcomeMessage;

  /// No description provided for @signupTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signupTitle;

  /// No description provided for @signupAccountChoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get signupAccountChoiceTitle;

  /// No description provided for @signupAccountChoiceDescription.
  ///
  /// In en, this message translates to:
  /// **'Create your axi.im account on axi.chat, then return here to log in.'**
  String get signupAccountChoiceDescription;

  /// No description provided for @signupCreateOnWebsite.
  ///
  /// In en, this message translates to:
  /// **'Create account on axi.chat'**
  String get signupCreateOnWebsite;

  /// No description provided for @signupUseAnotherServer.
  ///
  /// In en, this message translates to:
  /// **'Use another server'**
  String get signupUseAnotherServer;

  /// No description provided for @signupStepUsername.
  ///
  /// In en, this message translates to:
  /// **'Choose username'**
  String get signupStepUsername;

  /// No description provided for @signupStepPassword.
  ///
  /// In en, this message translates to:
  /// **'Create password'**
  String get signupStepPassword;

  /// No description provided for @signupStepCaptcha.
  ///
  /// In en, this message translates to:
  /// **'Verify captcha'**
  String get signupStepCaptcha;

  /// No description provided for @signupStepSetup.
  ///
  /// In en, this message translates to:
  /// **'Setup'**
  String get signupStepSetup;

  /// No description provided for @signupErrorPrefix.
  ///
  /// In en, this message translates to:
  /// **'Error: {message}'**
  String signupErrorPrefix(Object message);

  /// No description provided for @signupChooseServer.
  ///
  /// In en, this message translates to:
  /// **'Choose server'**
  String get signupChooseServer;

  /// No description provided for @signupCustomEndpointRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a server to continue.'**
  String get signupCustomEndpointRequired;

  /// No description provided for @signupRegisterPrefix.
  ///
  /// In en, this message translates to:
  /// **'Create your axi.im account at '**
  String get signupRegisterPrefix;

  /// No description provided for @signupRegisterFormSuffix.
  ///
  /// In en, this message translates to:
  /// **', then log in here. Or choose a custom server.'**
  String get signupRegisterFormSuffix;

  /// No description provided for @signupCustomServerDomainRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a custom server domain.'**
  String get signupCustomServerDomainRequired;

  /// No description provided for @authCustomServerTrailingDot.
  ///
  /// In en, this message translates to:
  /// **'Remove the dot at the end of the server domain.'**
  String get authCustomServerTrailingDot;

  /// No description provided for @signupCaptchaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Captcha unavailable'**
  String get signupCaptchaUnavailable;

  /// No description provided for @signupCaptchaChallenge.
  ///
  /// In en, this message translates to:
  /// **'Captcha challenge'**
  String get signupCaptchaChallenge;

  /// No description provided for @signupCaptchaFailed.
  ///
  /// In en, this message translates to:
  /// **'Captcha failed to load. Use reload to try again.'**
  String get signupCaptchaFailed;

  /// No description provided for @signupCaptchaLoading.
  ///
  /// In en, this message translates to:
  /// **'Captcha loading'**
  String get signupCaptchaLoading;

  /// No description provided for @signupCaptchaInstructions.
  ///
  /// In en, this message translates to:
  /// **'Enter the characters shown in this captcha image.'**
  String get signupCaptchaInstructions;

  /// No description provided for @signupCaptchaReload.
  ///
  /// In en, this message translates to:
  /// **'Reload captcha'**
  String get signupCaptchaReload;

  /// No description provided for @signupCaptchaReloadHint.
  ///
  /// In en, this message translates to:
  /// **'Get a new captcha image if you cannot read this one.'**
  String get signupCaptchaReloadHint;

  /// No description provided for @signupCaptchaPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter the above text'**
  String get signupCaptchaPlaceholder;

  /// No description provided for @signupCaptchaValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter the text from the image'**
  String get signupCaptchaValidation;

  /// No description provided for @signupContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get signupContinue;

  /// No description provided for @signupProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Signup progress'**
  String get signupProgressLabel;

  /// No description provided for @signupProgressValue.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}: {currentLabel}. {percent}% complete.'**
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  );

  /// No description provided for @signupProgressSection.
  ///
  /// In en, this message translates to:
  /// **'Account setup'**
  String get signupProgressSection;

  /// No description provided for @signupPasswordStrength.
  ///
  /// In en, this message translates to:
  /// **'Password strength'**
  String get signupPasswordStrength;

  /// No description provided for @signupPasswordBreached.
  ///
  /// In en, this message translates to:
  /// **'This password has been found in a hacked database.'**
  String get signupPasswordBreached;

  /// No description provided for @signupStrengthNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get signupStrengthNone;

  /// No description provided for @signupStrengthWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get signupStrengthWeak;

  /// No description provided for @signupStrengthMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get signupStrengthMedium;

  /// No description provided for @signupStrengthStronger.
  ///
  /// In en, this message translates to:
  /// **'Stronger'**
  String get signupStrengthStronger;

  /// No description provided for @signupRiskAcknowledgement.
  ///
  /// In en, this message translates to:
  /// **'I understand the risk'**
  String get signupRiskAcknowledgement;

  /// No description provided for @signupRiskError.
  ///
  /// In en, this message translates to:
  /// **'Check the box above to continue.'**
  String get signupRiskError;

  /// No description provided for @signupRiskAllowBreach.
  ///
  /// In en, this message translates to:
  /// **'Allow this password even though it appeared in a breach.'**
  String get signupRiskAllowBreach;

  /// No description provided for @signupRiskAllowWeak.
  ///
  /// In en, this message translates to:
  /// **'Allow this password even though it is considered weak.'**
  String get signupRiskAllowWeak;

  /// No description provided for @signupCaptchaErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Unable to load captcha.\nTap refresh to try again.'**
  String get signupCaptchaErrorMessage;

  /// No description provided for @signupAvatarRenderError.
  ///
  /// In en, this message translates to:
  /// **'Could not render that avatar.'**
  String get signupAvatarRenderError;

  /// No description provided for @signupAvatarLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load that avatar.'**
  String get signupAvatarLoadError;

  /// No description provided for @signupAvatarReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read that image.'**
  String get signupAvatarReadError;

  /// No description provided for @signupAvatarOpenError.
  ///
  /// In en, this message translates to:
  /// **'Unable to open that file.'**
  String get signupAvatarOpenError;

  /// No description provided for @signupAvatarInvalidImage.
  ///
  /// In en, this message translates to:
  /// **'That file is not a valid image.'**
  String get signupAvatarInvalidImage;

  /// No description provided for @signupAvatarSizeError.
  ///
  /// In en, this message translates to:
  /// **'Avatar must be under {kilobytes} KB.'**
  String signupAvatarSizeError(Object kilobytes);

  /// No description provided for @signupAvatarProcessError.
  ///
  /// In en, this message translates to:
  /// **'Unable to process that image.'**
  String get signupAvatarProcessError;

  /// No description provided for @signupAvatarEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit avatar'**
  String get signupAvatarEdit;

  /// No description provided for @signupAvatarUploadImage.
  ///
  /// In en, this message translates to:
  /// **'Upload image'**
  String get signupAvatarUploadImage;

  /// No description provided for @signupAvatarUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get signupAvatarUpload;

  /// No description provided for @signupAvatarShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get signupAvatarShuffle;

  /// No description provided for @signupAvatarMenuDescription.
  ///
  /// In en, this message translates to:
  /// **'We publish the avatar when your XMPP account is created.'**
  String get signupAvatarMenuDescription;

  /// No description provided for @avatarSaveAvatar.
  ///
  /// In en, this message translates to:
  /// **'Save avatar'**
  String get avatarSaveAvatar;

  /// No description provided for @avatarUseThis.
  ///
  /// In en, this message translates to:
  /// **'Set avatar'**
  String get avatarUseThis;

  /// No description provided for @signupAvatarBackgroundColor.
  ///
  /// In en, this message translates to:
  /// **'Change background'**
  String get signupAvatarBackgroundColor;

  /// No description provided for @signupAvatarDefaultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Default avatars'**
  String get signupAvatarDefaultsTitle;

  /// No description provided for @signupAvatarCategoryAbstract.
  ///
  /// In en, this message translates to:
  /// **'Abstract'**
  String get signupAvatarCategoryAbstract;

  /// No description provided for @signupAvatarCategoryScience.
  ///
  /// In en, this message translates to:
  /// **'Science'**
  String get signupAvatarCategoryScience;

  /// No description provided for @signupAvatarCategorySports.
  ///
  /// In en, this message translates to:
  /// **'Sports'**
  String get signupAvatarCategorySports;

  /// No description provided for @signupAvatarCategoryMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get signupAvatarCategoryMusic;

  /// No description provided for @notificationsRestartTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart the app'**
  String get notificationsRestartTitle;

  /// No description provided for @notificationsRestartSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Permissions are enabled. Close and reopen Axichat to start background messaging.'**
  String get notificationsRestartSubtitle;

  /// No description provided for @notificationsMessageToggle.
  ///
  /// In en, this message translates to:
  /// **'Background notifications'**
  String get notificationsMessageToggle;

  /// No description provided for @notificationsPermissionEnabled.
  ///
  /// In en, this message translates to:
  /// **'Notifications are allowed on this device.'**
  String get notificationsPermissionEnabled;

  /// No description provided for @notificationsPermissionDisabled.
  ///
  /// In en, this message translates to:
  /// **'Notifications are not allowed on this device.'**
  String get notificationsPermissionDisabled;

  /// No description provided for @notificationsPermissionEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable notifications'**
  String get notificationsPermissionEnable;

  /// No description provided for @notificationsPermissionSettings.
  ///
  /// In en, this message translates to:
  /// **'Open notification settings'**
  String get notificationsPermissionSettings;

  /// No description provided for @notificationsPermissionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update notification permission. Try again.'**
  String get notificationsPermissionFailed;

  /// No description provided for @notificationsRequiresRestart.
  ///
  /// In en, this message translates to:
  /// **'Keep receiving messages while Axichat is in the background.'**
  String get notificationsRequiresRestart;

  /// No description provided for @notificationsDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable message notifications'**
  String get notificationsDialogTitle;

  /// No description provided for @notificationsDialogIgnore.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notificationsDialogIgnore;

  /// No description provided for @notificationsDialogContinue.
  ///
  /// In en, this message translates to:
  /// **'Enable notifications'**
  String get notificationsDialogContinue;

  /// No description provided for @notificationsDialogDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep receiving messages while Axichat is in the background. You can mute individual chats later.'**
  String get notificationsDialogDescription;

  /// No description provided for @calendarAdjustStartMinus.
  ///
  /// In en, this message translates to:
  /// **'Start -15m'**
  String get calendarAdjustStartMinus;

  /// No description provided for @calendarAdjustStartPlus.
  ///
  /// In en, this message translates to:
  /// **'Start +15m'**
  String get calendarAdjustStartPlus;

  /// No description provided for @calendarAdjustEndMinus.
  ///
  /// In en, this message translates to:
  /// **'End -15m'**
  String get calendarAdjustEndMinus;

  /// No description provided for @calendarAdjustEndPlus.
  ///
  /// In en, this message translates to:
  /// **'End +15m'**
  String get calendarAdjustEndPlus;

  /// No description provided for @calendarCopyToClipboardAction.
  ///
  /// In en, this message translates to:
  /// **'Copy to Clipboard'**
  String get calendarCopyToClipboardAction;

  /// No description provided for @calendarCopyLocation.
  ///
  /// In en, this message translates to:
  /// **'Location: {location}'**
  String calendarCopyLocation(Object location);

  /// No description provided for @calendarTaskCopied.
  ///
  /// In en, this message translates to:
  /// **'Task copied'**
  String get calendarTaskCopied;

  /// No description provided for @calendarTaskCopiedPasteInstructionPointer.
  ///
  /// In en, this message translates to:
  /// **'Task copied. Right-click a calendar cell to paste.'**
  String get calendarTaskCopiedPasteInstructionPointer;

  /// No description provided for @calendarTaskCopiedPasteInstructionTouch.
  ///
  /// In en, this message translates to:
  /// **'Task copied. Long-press a calendar cell to paste.'**
  String get calendarTaskCopiedPasteInstructionTouch;

  /// No description provided for @calendarTaskCopiedClipboard.
  ///
  /// In en, this message translates to:
  /// **'Task copied to clipboard'**
  String get calendarTaskCopiedClipboard;

  /// No description provided for @calendarCopyTask.
  ///
  /// In en, this message translates to:
  /// **'Copy Task'**
  String get calendarCopyTask;

  /// No description provided for @calendarDeleteTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get calendarDeleteTask;

  /// No description provided for @calendarSelectionNoneShort.
  ///
  /// In en, this message translates to:
  /// **'No tasks selected.'**
  String get calendarSelectionNoneShort;

  /// No description provided for @calendarSelectionMixedRecurrence.
  ///
  /// In en, this message translates to:
  /// **'Tasks have different recurrence settings. Updates will apply to all selected tasks.'**
  String get calendarSelectionMixedRecurrence;

  /// No description provided for @calendarSelectionNoTasksHint.
  ///
  /// In en, this message translates to:
  /// **'No tasks selected. Use the Select option in the calendar to pick tasks to edit.'**
  String get calendarSelectionNoTasksHint;

  /// No description provided for @calendarSelectionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from selection'**
  String get calendarSelectionRemove;

  /// No description provided for @calendarAdvancedLabel.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get calendarAdvancedLabel;

  /// No description provided for @calendarTaskDetailsSection.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get calendarTaskDetailsSection;

  /// No description provided for @calendarTaskSortTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sort tasks'**
  String get calendarTaskSortTooltip;

  /// No description provided for @calendarTaskSortManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get calendarTaskSortManual;

  /// No description provided for @calendarTaskOrderSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save task order.'**
  String get calendarTaskOrderSaveFailed;

  /// No description provided for @calendarReminderOrderSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save reminder order.'**
  String get calendarReminderOrderSaveFailed;

  /// No description provided for @calendarTaskSortDateAdded.
  ///
  /// In en, this message translates to:
  /// **'Date added'**
  String get calendarTaskSortDateAdded;

  /// No description provided for @calendarTaskSortImportance.
  ///
  /// In en, this message translates to:
  /// **'Importance'**
  String get calendarTaskSortImportance;

  /// No description provided for @calendarUnscheduledTitle.
  ///
  /// In en, this message translates to:
  /// **'Unscheduled tasks'**
  String get calendarUnscheduledTitle;

  /// No description provided for @calendarUnscheduledEmptyLabel.
  ///
  /// In en, this message translates to:
  /// **'No unscheduled tasks'**
  String get calendarUnscheduledEmptyLabel;

  /// No description provided for @calendarUnscheduledEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Tasks you add will appear here'**
  String get calendarUnscheduledEmptyHint;

  /// No description provided for @calendarRemindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get calendarRemindersTitle;

  /// No description provided for @calendarRemindersEmptyLabel.
  ///
  /// In en, this message translates to:
  /// **'No reminders yet'**
  String get calendarRemindersEmptyLabel;

  /// No description provided for @calendarRemindersEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Add a deadline to create a reminder'**
  String get calendarRemindersEmptyHint;

  /// No description provided for @calendarNothingHere.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get calendarNothingHere;

  /// No description provided for @calendarTaskNotFound.
  ///
  /// In en, this message translates to:
  /// **'Task not found'**
  String get calendarTaskNotFound;

  /// No description provided for @calendarDayEventsTitle.
  ///
  /// In en, this message translates to:
  /// **'Day events'**
  String get calendarDayEventsTitle;

  /// No description provided for @calendarDayEventsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No day-level events for this date'**
  String get calendarDayEventsEmpty;

  /// No description provided for @calendarMonthEmpty.
  ///
  /// In en, this message translates to:
  /// **'No events or meetings this month'**
  String get calendarMonthEmpty;

  /// No description provided for @calendarMonthAgendaTitle.
  ///
  /// In en, this message translates to:
  /// **'Meetings and all-day events'**
  String get calendarMonthAgendaTitle;

  /// No description provided for @calendarMonthAgendaDescription.
  ///
  /// In en, this message translates to:
  /// **'Open Day view for scheduled tasks.'**
  String get calendarMonthAgendaDescription;

  /// No description provided for @calendarDayEventsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add day event'**
  String get calendarDayEventsAdd;

  /// No description provided for @accessibilityNewContactLabel.
  ///
  /// In en, this message translates to:
  /// **'Contact address'**
  String get accessibilityNewContactLabel;

  /// No description provided for @accessibilityNewContactHint.
  ///
  /// In en, this message translates to:
  /// **'someone@example.com'**
  String get accessibilityNewContactHint;

  /// No description provided for @accessibilityStartChat.
  ///
  /// In en, this message translates to:
  /// **'Start chat'**
  String get accessibilityStartChat;

  /// No description provided for @accessibilityStartChatHint.
  ///
  /// In en, this message translates to:
  /// **'Submit this address to start a conversation.'**
  String get accessibilityStartChatHint;

  /// No description provided for @accessibilityMessagesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get accessibilityMessagesEmpty;

  /// No description provided for @accessibilityMessageNoContent.
  ///
  /// In en, this message translates to:
  /// **'No message content'**
  String get accessibilityMessageNoContent;

  /// No description provided for @accessibilityActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get accessibilityActionsTitle;

  /// No description provided for @accessibilityReadNewMessages.
  ///
  /// In en, this message translates to:
  /// **'Read new messages'**
  String get accessibilityReadNewMessages;

  /// No description provided for @accessibilityUnreadSummaryDescription.
  ///
  /// In en, this message translates to:
  /// **'Focus on conversations with unread messages'**
  String get accessibilityUnreadSummaryDescription;

  /// No description provided for @accessibilityStartNewChat.
  ///
  /// In en, this message translates to:
  /// **'Start a new chat'**
  String get accessibilityStartNewChat;

  /// No description provided for @accessibilityStartNewChatDescription.
  ///
  /// In en, this message translates to:
  /// **'Pick a contact or type an address'**
  String get accessibilityStartNewChatDescription;

  /// No description provided for @accessibilityInvitesTitle.
  ///
  /// In en, this message translates to:
  /// **'Invites'**
  String get accessibilityInvitesTitle;

  /// No description provided for @accessibilityPendingInvites.
  ///
  /// In en, this message translates to:
  /// **'Pending invites'**
  String get accessibilityPendingInvites;

  /// No description provided for @accessibilityAcceptInvite.
  ///
  /// In en, this message translates to:
  /// **'Accept invite'**
  String get accessibilityAcceptInvite;

  /// No description provided for @accessibilityInviteAccepted.
  ///
  /// In en, this message translates to:
  /// **'Invite accepted'**
  String get accessibilityInviteAccepted;

  /// No description provided for @accessibilityInviteDismissed.
  ///
  /// In en, this message translates to:
  /// **'Invite dismissed'**
  String get accessibilityInviteDismissed;

  /// No description provided for @accessibilityInviteUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to update invite'**
  String get accessibilityInviteUpdateFailed;

  /// No description provided for @accessibilityUnreadEmpty.
  ///
  /// In en, this message translates to:
  /// **'No unread conversations'**
  String get accessibilityUnreadEmpty;

  /// No description provided for @accessibilityInvitesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pending invites'**
  String get accessibilityInvitesEmpty;

  /// No description provided for @accessibilityMessagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get accessibilityMessagesTitle;

  /// No description provided for @accessibilityNoConversationSelected.
  ///
  /// In en, this message translates to:
  /// **'No conversation selected'**
  String get accessibilityNoConversationSelected;

  /// No description provided for @accessibilityMessagesWithContact.
  ///
  /// In en, this message translates to:
  /// **'Messages with {name}'**
  String accessibilityMessagesWithContact(Object name);

  /// No description provided for @accessibilityMessageLabel.
  ///
  /// In en, this message translates to:
  /// **'{sender} at {timestamp}: {body}'**
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  );

  /// No description provided for @accessibilityMessageSent.
  ///
  /// In en, this message translates to:
  /// **'Message sent.'**
  String get accessibilityMessageSent;

  /// No description provided for @accessibilityDiscardWarning.
  ///
  /// In en, this message translates to:
  /// **'Leave again to discard your unsaved changes.'**
  String get accessibilityDiscardWarning;

  /// No description provided for @accessibilityDraftLoaded.
  ///
  /// In en, this message translates to:
  /// **'Draft loaded. Press Escape to exit or Save to keep edits.'**
  String get accessibilityDraftLoaded;

  /// No description provided for @accessibilityDraftLabel.
  ///
  /// In en, this message translates to:
  /// **'Draft {id}'**
  String accessibilityDraftLabel(Object id);

  /// No description provided for @accessibilityDraftLabelWithRecipients.
  ///
  /// In en, this message translates to:
  /// **'Draft to {recipients}'**
  String accessibilityDraftLabelWithRecipients(Object recipients);

  /// No description provided for @accessibilityDraftPreview.
  ///
  /// In en, this message translates to:
  /// **'{recipients} — {preview}'**
  String accessibilityDraftPreview(Object recipients, Object preview);

  /// No description provided for @accessibilityIncomingMessageStatus.
  ///
  /// In en, this message translates to:
  /// **'New message from {sender} at {time}'**
  String accessibilityIncomingMessageStatus(Object sender, Object time);

  /// No description provided for @accessibilityAttachmentWithName.
  ///
  /// In en, this message translates to:
  /// **'Attachment: {filename}'**
  String accessibilityAttachmentWithName(Object filename);

  /// No description provided for @accessibilityAttachmentGeneric.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get accessibilityAttachmentGeneric;

  /// No description provided for @accessibilityUploadAvailable.
  ///
  /// In en, this message translates to:
  /// **'Upload available'**
  String get accessibilityUploadAvailable;

  /// No description provided for @accessibilityUnknownContact.
  ///
  /// In en, this message translates to:
  /// **'Unknown contact'**
  String get accessibilityUnknownContact;

  /// No description provided for @accessibilityChooseContact.
  ///
  /// In en, this message translates to:
  /// **'Choose a contact'**
  String get accessibilityChooseContact;

  /// No description provided for @accessibilityUnreadConversations.
  ///
  /// In en, this message translates to:
  /// **'Unread conversations'**
  String get accessibilityUnreadConversations;

  /// No description provided for @accessibilityStartNewAddress.
  ///
  /// In en, this message translates to:
  /// **'Start a new address'**
  String get accessibilityStartNewAddress;

  /// No description provided for @accessibilityConversationWith.
  ///
  /// In en, this message translates to:
  /// **'Conversation with {name}'**
  String accessibilityConversationWith(Object name);

  /// No description provided for @accessibilityConversationLabel.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get accessibilityConversationLabel;

  /// No description provided for @accessibilityDialogLabel.
  ///
  /// In en, this message translates to:
  /// **'Accessibility actions dialog'**
  String get accessibilityDialogLabel;

  /// No description provided for @accessibilityDialogHint.
  ///
  /// In en, this message translates to:
  /// **'Press Tab to reach shortcut instructions, use arrow keys inside lists, Shift plus arrows to move between groups, or Escape to exit.'**
  String get accessibilityDialogHint;

  /// No description provided for @accessibilityNoActionsAvailable.
  ///
  /// In en, this message translates to:
  /// **'No actions available right now'**
  String get accessibilityNoActionsAvailable;

  /// No description provided for @accessibilityBreadcrumbLabel.
  ///
  /// In en, this message translates to:
  /// **'Step {position} of {total}: {label}. Activate to jump to this step.'**
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  );

  /// No description provided for @accessibilityShortcutOpenMenu.
  ///
  /// In en, this message translates to:
  /// **'Open menu'**
  String get accessibilityShortcutOpenMenu;

  /// No description provided for @accessibilityShortcutBack.
  ///
  /// In en, this message translates to:
  /// **'Back a step or close'**
  String get accessibilityShortcutBack;

  /// No description provided for @accessibilityShortcutNextFocus.
  ///
  /// In en, this message translates to:
  /// **'Next focus target'**
  String get accessibilityShortcutNextFocus;

  /// No description provided for @accessibilityShortcutPreviousFocus.
  ///
  /// In en, this message translates to:
  /// **'Previous focus target'**
  String get accessibilityShortcutPreviousFocus;

  /// No description provided for @accessibilityShortcutActivateItem.
  ///
  /// In en, this message translates to:
  /// **'Activate item'**
  String get accessibilityShortcutActivateItem;

  /// No description provided for @accessibilityShortcutNextItem.
  ///
  /// In en, this message translates to:
  /// **'Next item'**
  String get accessibilityShortcutNextItem;

  /// No description provided for @accessibilityShortcutPreviousItem.
  ///
  /// In en, this message translates to:
  /// **'Previous item'**
  String get accessibilityShortcutPreviousItem;

  /// No description provided for @accessibilityShortcutNextGroup.
  ///
  /// In en, this message translates to:
  /// **'Next group'**
  String get accessibilityShortcutNextGroup;

  /// No description provided for @accessibilityShortcutPreviousGroup.
  ///
  /// In en, this message translates to:
  /// **'Previous group'**
  String get accessibilityShortcutPreviousGroup;

  /// No description provided for @accessibilityShortcutFirstItem.
  ///
  /// In en, this message translates to:
  /// **'First item'**
  String get accessibilityShortcutFirstItem;

  /// No description provided for @accessibilityShortcutLastItem.
  ///
  /// In en, this message translates to:
  /// **'Last item'**
  String get accessibilityShortcutLastItem;

  /// No description provided for @shortcutEnableTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable keyboard shortcuts?'**
  String get shortcutEnableTitle;

  /// No description provided for @shortcutEnableDescription.
  ///
  /// In en, this message translates to:
  /// **'Enable shortcuts on this device and run the command now. You can change them in Settings.'**
  String get shortcutEnableDescription;

  /// No description provided for @shortcutEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get shortcutEnable;

  /// No description provided for @shortcutKeepOff.
  ///
  /// In en, this message translates to:
  /// **'Keep off'**
  String get shortcutKeepOff;

  /// No description provided for @shortcutRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get shortcutRestore;

  /// No description provided for @shortcutUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Unassigned'**
  String get shortcutUnassigned;

  /// No description provided for @shortcutRecord.
  ///
  /// In en, this message translates to:
  /// **'Press a key combination. Escape cancels.'**
  String get shortcutRecord;

  /// No description provided for @shortcutReserved.
  ///
  /// In en, this message translates to:
  /// **'Choose another combination with Ctrl or ⌘ and a letter or number.'**
  String get shortcutReserved;

  /// No description provided for @shortcutDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This shortcut is already in use.'**
  String get shortcutDuplicate;

  /// No description provided for @shortcutNavigation.
  ///
  /// In en, this message translates to:
  /// **'Keyboard navigation'**
  String get shortcutNavigation;

  /// No description provided for @shortcutZoomReset.
  ///
  /// In en, this message translates to:
  /// **'Reset zoom'**
  String get shortcutZoomReset;

  /// No description provided for @accessibilityKeyboardShortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get accessibilityKeyboardShortcutsTitle;

  /// No description provided for @accessibilityKeyboardShortcutAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcut: {description}'**
  String accessibilityKeyboardShortcutAnnouncement(Object description);

  /// No description provided for @accessibilityTextFieldHint.
  ///
  /// In en, this message translates to:
  /// **'Enter text. Use Tab to move forward or Escape to go back or close the menu.'**
  String get accessibilityTextFieldHint;

  /// No description provided for @accessibilityLoadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get accessibilityLoadingLabel;

  /// No description provided for @accessibilityComposerPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Type a message'**
  String get accessibilityComposerPlaceholder;

  /// No description provided for @accessibilityRecipientLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipient {name}'**
  String accessibilityRecipientLabel(Object name);

  /// No description provided for @accessibilityRecipientRemoveHint.
  ///
  /// In en, this message translates to:
  /// **'Press backspace or delete to remove'**
  String get accessibilityRecipientRemoveHint;

  /// No description provided for @accessibilityMessageActionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Message actions'**
  String get accessibilityMessageActionsLabel;

  /// No description provided for @accessibilityMessageActionsHint.
  ///
  /// In en, this message translates to:
  /// **'Save as draft or send this message'**
  String get accessibilityMessageActionsHint;

  /// No description provided for @accessibilityMessagePosition.
  ///
  /// In en, this message translates to:
  /// **'Message {position} of {total}'**
  String accessibilityMessagePosition(Object position, Object total);

  /// No description provided for @accessibilityNoMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages'**
  String get accessibilityNoMessages;

  /// No description provided for @accessibilityMessageMetadata.
  ///
  /// In en, this message translates to:
  /// **'From {sender} at {timestamp}'**
  String accessibilityMessageMetadata(Object sender, Object timestamp);

  /// No description provided for @accessibilityMessageFrom.
  ///
  /// In en, this message translates to:
  /// **'From {sender}'**
  String accessibilityMessageFrom(Object sender);

  /// No description provided for @accessibilityMessageNavigationHint.
  ///
  /// In en, this message translates to:
  /// **'Use arrow keys to move between messages. Shift plus arrows switches groups. Press Escape to exit.'**
  String get accessibilityMessageNavigationHint;

  /// No description provided for @accessibilitySectionSummary.
  ///
  /// In en, this message translates to:
  /// **'{section} section with {count} items'**
  String accessibilitySectionSummary(Object section, Object count);

  /// No description provided for @accessibilityActionListLabel.
  ///
  /// In en, this message translates to:
  /// **'Accessibility action list with {count} items'**
  String accessibilityActionListLabel(Object count);

  /// No description provided for @accessibilityActionListHint.
  ///
  /// In en, this message translates to:
  /// **'Use arrow keys to move, Shift plus arrows to switch groups, Home or End to jump, Enter to activate, Escape to exit.'**
  String get accessibilityActionListHint;

  /// No description provided for @accessibilityActionItemPosition.
  ///
  /// In en, this message translates to:
  /// **'Item {position} of {total} in {section}'**
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  );

  /// No description provided for @accessibilityActionReadOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Use arrow keys to move through the list'**
  String get accessibilityActionReadOnlyHint;

  /// No description provided for @accessibilityActionActivateHint.
  ///
  /// In en, this message translates to:
  /// **'Press Enter to activate'**
  String get accessibilityActionActivateHint;

  /// No description provided for @accessibilityDismissHighlight.
  ///
  /// In en, this message translates to:
  /// **'Dismiss highlight'**
  String get accessibilityDismissHighlight;

  /// No description provided for @accessibilityNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get accessibilityNeedsAttention;

  /// No description provided for @profileJumpToTop.
  ///
  /// In en, this message translates to:
  /// **'Back to top'**
  String get profileJumpToTop;

  /// No description provided for @settingsWebsiteLabel.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get settingsWebsiteLabel;

  /// No description provided for @settingsDonateLabel.
  ///
  /// In en, this message translates to:
  /// **'Donate'**
  String get settingsDonateLabel;

  /// No description provided for @settingsSupportAxichat.
  ///
  /// In en, this message translates to:
  /// **'Support Axichat'**
  String get settingsSupportAxichat;

  /// No description provided for @settingsDonationDescription.
  ///
  /// In en, this message translates to:
  /// **'Donations help maintain Axichat and keep its servers running.'**
  String get settingsDonationDescription;

  /// No description provided for @settingsDonationDonated.
  ///
  /// In en, this message translates to:
  /// **'I donated'**
  String get settingsDonationDonated;

  /// No description provided for @settingsDonationThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you for supporting Axichat!'**
  String get settingsDonationThanks;

  /// No description provided for @settingsDonationHidden.
  ///
  /// In en, this message translates to:
  /// **'You can still donate on the Axichat website or in Settings → About → Donate.'**
  String get settingsDonationHidden;

  /// No description provided for @profileFeedbackPromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Please help us improve Axichat'**
  String get profileFeedbackPromptTitle;

  /// No description provided for @profileFeedbackReadAll.
  ///
  /// In en, this message translates to:
  /// **'We read all feedback.'**
  String get profileFeedbackReadAll;

  /// No description provided for @profileFeedbackIssueQuestion.
  ///
  /// In en, this message translates to:
  /// **'Is there anything annoying or broken in Axichat?'**
  String get profileFeedbackIssueQuestion;

  /// No description provided for @profileFeedbackFeatureQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are there any features you would like added?'**
  String get profileFeedbackFeatureQuestion;

  /// No description provided for @profileFeedbackAction.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get profileFeedbackAction;

  /// No description provided for @profileFeedbackAlreadyResponded.
  ///
  /// In en, this message translates to:
  /// **'Already responded'**
  String get profileFeedbackAlreadyResponded;

  /// No description provided for @profileFeedbackHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get profileFeedbackHide;

  /// No description provided for @profileFeedbackDontAskAgain.
  ///
  /// In en, this message translates to:
  /// **'Don\'t ask again'**
  String get profileFeedbackDontAskAgain;

  /// No description provided for @profileFeedbackAnswerPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Write your feedback'**
  String get profileFeedbackAnswerPlaceholder;

  /// No description provided for @profileFeedbackAnswerRequired.
  ///
  /// In en, this message translates to:
  /// **'Answer at least one question before sending.'**
  String get profileFeedbackAnswerRequired;

  /// No description provided for @profileFeedbackEmailSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat feedback'**
  String get profileFeedbackEmailSubject;

  /// No description provided for @profileFeedbackThankYou.
  ///
  /// In en, this message translates to:
  /// **'Thank you for helping us improve Axichat!'**
  String get profileFeedbackThankYou;

  /// No description provided for @profileFeedbackSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Feedback could not be sent.'**
  String get profileFeedbackSendFailed;

  /// No description provided for @settingsMastodonLabel.
  ///
  /// In en, this message translates to:
  /// **'Mastodon'**
  String get settingsMastodonLabel;

  /// No description provided for @settingsGithubLabel.
  ///
  /// In en, this message translates to:
  /// **'GitHub'**
  String get settingsGithubLabel;

  /// No description provided for @profileJidDescription.
  ///
  /// In en, this message translates to:
  /// **'This is your Jabber ID. Comprised of your username and domain, it\'s a unique address that represents you on the XMPP network.'**
  String get profileJidDescription;

  /// No description provided for @profileResourceDescription.
  ///
  /// In en, this message translates to:
  /// **'This is your XMPP resource. Every device you use has a different one, which is why your phone can have a different presence to your desktop.'**
  String get profileResourceDescription;

  /// No description provided for @profileStatusPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Status message'**
  String get profileStatusPlaceholder;

  /// No description provided for @profileArchives.
  ///
  /// In en, this message translates to:
  /// **'View archives'**
  String get profileArchives;

  /// No description provided for @profileEditAvatar.
  ///
  /// In en, this message translates to:
  /// **'Edit avatar'**
  String get profileEditAvatar;

  /// No description provided for @profileLinkedEmailAccounts.
  ///
  /// In en, this message translates to:
  /// **'Email accounts'**
  String get profileLinkedEmailAccounts;

  /// No description provided for @externalEmailAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected email accounts'**
  String get externalEmailAccountsTitle;

  /// No description provided for @externalEmailAccountsDescription.
  ///
  /// In en, this message translates to:
  /// **'Read and manage your existing email in Axichat.'**
  String get externalEmailAccountsDescription;

  /// No description provided for @externalEmailAccountsDeviceNotice.
  ///
  /// In en, this message translates to:
  /// **'Connect each account separately on every device you use.'**
  String get externalEmailAccountsDeviceNotice;

  /// No description provided for @externalEmailAccountsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No external email accounts are connected on this device.'**
  String get externalEmailAccountsEmpty;

  /// No description provided for @externalEmailAccountAdd.
  ///
  /// In en, this message translates to:
  /// **'Connect email account'**
  String get externalEmailAccountAdd;

  /// No description provided for @externalEmailAccountUpdatePassword.
  ///
  /// In en, this message translates to:
  /// **'Edit account settings'**
  String get externalEmailAccountUpdatePassword;

  /// No description provided for @externalEmailAccountAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get externalEmailAccountAddressLabel;

  /// No description provided for @externalEmailAccountAppPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'App password'**
  String get externalEmailAccountAppPasswordLabel;

  /// No description provided for @externalEmailAccountAppPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Create an app password in your email provider\'s security settings. Your normal account password may not work.'**
  String get externalEmailAccountAppPasswordDescription;

  /// No description provided for @externalEmailAccountGmailAppPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'For Gmail, turn on 2-Step Verification and create a 16-character app password for Axichat in your Google Account security settings.'**
  String get externalEmailAccountGmailAppPasswordDescription;

  /// No description provided for @externalEmailAccountStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get externalEmailAccountStatusConnected;

  /// No description provided for @externalEmailAccountStatusAuthenticationRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign-in required'**
  String get externalEmailAccountStatusAuthenticationRequired;

  /// No description provided for @externalEmailAccountRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove email account from this device?'**
  String get externalEmailAccountRemoveTitle;

  /// No description provided for @externalEmailAccountRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'Axichat will stop connecting to {account} on this device. Mail already imported into Axichat stays in your local history. The provider mailbox and connections on your other devices are unchanged.'**
  String externalEmailAccountRemoveMessage(String account);

  /// No description provided for @externalEmailAccountInvalidAddress.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get externalEmailAccountInvalidAddress;

  /// No description provided for @externalEmailAccountMissingPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter the password required by your provider.'**
  String get externalEmailAccountMissingPassword;

  /// No description provided for @externalEmailAccountDuplicate.
  ///
  /// In en, this message translates to:
  /// **'That email account is already connected on this device.'**
  String get externalEmailAccountDuplicate;

  /// No description provided for @externalEmailAccountPrincipalAddress.
  ///
  /// In en, this message translates to:
  /// **'Connect an account other than your main Axichat account.'**
  String get externalEmailAccountPrincipalAddress;

  /// No description provided for @externalEmailAccountAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'The provider rejected sign-in. Check your login name, password, and the provider’s setup instructions.'**
  String get externalEmailAccountAuthenticationFailed;

  /// No description provided for @externalEmailAccountConfigurationFailed.
  ///
  /// In en, this message translates to:
  /// **'Axichat could not configure that email account. Check the provider settings and try again.'**
  String get externalEmailAccountConfigurationFailed;

  /// No description provided for @externalEmailAccountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Connecting external email accounts is currently unavailable.'**
  String get externalEmailAccountUnavailable;

  /// No description provided for @chatExternalMailboxReceivedAt.
  ///
  /// In en, this message translates to:
  /// **'Received at {mailbox}'**
  String chatExternalMailboxReceivedAt(String mailbox);

  /// No description provided for @chatExternalMailboxSender.
  ///
  /// In en, this message translates to:
  /// **'Received at {mailbox} · Replying from {sender}'**
  String chatExternalMailboxSender(String mailbox, String sender);

  /// No description provided for @chatExternalMailboxReadOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Received through {mailbox}'**
  String chatExternalMailboxReadOnlyTitle(String mailbox);

  /// No description provided for @chatExternalMailboxReadOnlyDescription.
  ///
  /// In en, this message translates to:
  /// **'Sending from this mailbox is currently unavailable. You can use your main account in a separate chat.'**
  String get chatExternalMailboxReadOnlyDescription;

  /// No description provided for @chatExternalMailboxUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get chatExternalMailboxUpgrade;

  /// No description provided for @chatExternalMailboxNotLinked.
  ///
  /// In en, this message translates to:
  /// **'Sent messages only · Connect {mailbox} on this device for incoming mail and history.'**
  String chatExternalMailboxNotLinked(String mailbox);

  /// No description provided for @chatExternalMailboxReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Mail received at {mailbox} is read-only on this plan.'**
  String chatExternalMailboxReadOnly(String mailbox);

  /// No description provided for @chatExternalMailboxReplyFromPrincipal.
  ///
  /// In en, this message translates to:
  /// **'Reply from {principal}'**
  String chatExternalMailboxReplyFromPrincipal(String principal);

  /// No description provided for @draftExternalSenderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Reconnect {sender} to send this draft, or switch to {principal}.'**
  String draftExternalSenderUnavailable(String sender, String principal);

  /// No description provided for @profileBlocklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Blocklist'**
  String get profileBlocklistTitle;

  /// No description provided for @profileChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get profileChangePassword;

  /// No description provided for @profileDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get profileDeleteAccount;

  /// No description provided for @profileExportActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Export {label}'**
  String profileExportActionLabel(Object label);

  /// No description provided for @profileExportXmppMessagesLabel.
  ///
  /// In en, this message translates to:
  /// **'XMPP messages'**
  String get profileExportXmppMessagesLabel;

  /// No description provided for @profileExportXmppContactsLabel.
  ///
  /// In en, this message translates to:
  /// **'XMPP contacts'**
  String get profileExportXmppContactsLabel;

  /// No description provided for @profileExportEmailMessagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Emails (.eml)'**
  String get profileExportEmailMessagesLabel;

  /// No description provided for @profileExportEmailContactsLabel.
  ///
  /// In en, this message translates to:
  /// **'Email contacts'**
  String get profileExportEmailContactsLabel;

  /// No description provided for @profileExportShareText.
  ///
  /// In en, this message translates to:
  /// **'Axichat export: {label}'**
  String profileExportShareText(Object label);

  /// No description provided for @profileExportShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat {label} export'**
  String profileExportShareSubject(Object label);

  /// No description provided for @profileExportReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'{label} export saved.'**
  String profileExportReadyMessage(Object label);

  /// No description provided for @profileExportEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'No {label} to export.'**
  String profileExportEmptyMessage(Object label);

  /// No description provided for @profileExportFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Unable to export {label}.'**
  String profileExportFailedMessage(Object label);

  /// No description provided for @profileExportTooLargeForDeviceMessage.
  ///
  /// In en, this message translates to:
  /// **'{label} export is too large to save on this device.'**
  String profileExportTooLargeForDeviceMessage(Object label);

  /// No description provided for @profileExportIncompleteMessage.
  ///
  /// In en, this message translates to:
  /// **'{label} export saved with warnings. Some email content or attachments were not included; see warnings.txt in the ZIP.'**
  String profileExportIncompleteMessage(Object label);

  /// No description provided for @profileMessageExportWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Export messages'**
  String get profileMessageExportWarningTitle;

  /// No description provided for @profileMessageExportWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Message exports are unencrypted and may be readable by other apps or cloud services.'**
  String get profileMessageExportWarningMessage;

  /// No description provided for @profileExportShareUnsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'Sharing isn\'t available on this platform. {label} export saved to {path}.'**
  String profileExportShareUnsupportedMessage(Object label, Object path);

  /// No description provided for @profileExportCopyPathAction.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get profileExportCopyPathAction;

  /// No description provided for @profileExportPathCopiedMessage.
  ///
  /// In en, this message translates to:
  /// **'Export path copied to clipboard.'**
  String get profileExportPathCopiedMessage;

  /// No description provided for @profileExportFormatTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose export format'**
  String get profileExportFormatTitle;

  /// No description provided for @profileExportFormatCsvTitle.
  ///
  /// In en, this message translates to:
  /// **'CSV (.csv)'**
  String get profileExportFormatCsvTitle;

  /// No description provided for @profileExportFormatCsvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Works with most address books.'**
  String get profileExportFormatCsvSubtitle;

  /// No description provided for @profileExportFormatVcardTitle.
  ///
  /// In en, this message translates to:
  /// **'vCard (.vcf)'**
  String get profileExportFormatVcardTitle;

  /// No description provided for @profileExportFormatVcardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Standard contact cards.'**
  String get profileExportFormatVcardSubtitle;

  /// No description provided for @profileExportCsvHeaderName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get profileExportCsvHeaderName;

  /// No description provided for @profileExportCsvHeaderAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get profileExportCsvHeaderAddress;

  /// No description provided for @profileExportContactsFilenameFallback.
  ///
  /// In en, this message translates to:
  /// **'contacts'**
  String get profileExportContactsFilenameFallback;

  /// No description provided for @termsAcceptLabel.
  ///
  /// In en, this message translates to:
  /// **'I accept the terms and conditions'**
  String get termsAcceptLabel;

  /// No description provided for @termsAgreementPrefix.
  ///
  /// In en, this message translates to:
  /// **'You agree to our '**
  String get termsAgreementPrefix;

  /// No description provided for @termsAgreementTerms.
  ///
  /// In en, this message translates to:
  /// **'terms'**
  String get termsAgreementTerms;

  /// No description provided for @termsAgreementAnd.
  ///
  /// In en, this message translates to:
  /// **' and '**
  String get termsAgreementAnd;

  /// No description provided for @termsAgreementPrivacy.
  ///
  /// In en, this message translates to:
  /// **'privacy'**
  String get termsAgreementPrivacy;

  /// No description provided for @termsAgreementError.
  ///
  /// In en, this message translates to:
  /// **'You must accept the terms and conditions'**
  String get termsAgreementError;

  /// No description provided for @commonContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get commonContinue;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get commonRemove;

  /// No description provided for @commonSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get commonSend;

  /// No description provided for @commonDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get commonDismiss;

  /// No description provided for @settingsButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsButtonLabel;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsSectionAccount;

  /// No description provided for @settingsSectionData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get settingsSectionData;

  /// No description provided for @settingsSectionImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get settingsSectionImportant;

  /// No description provided for @settingsSectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsSectionAppearance;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsSyncStatusNotSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synced'**
  String get settingsSyncStatusNotSynced;

  /// No description provided for @settingsSaveStatusNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get settingsSaveStatusNotSaved;

  /// No description provided for @settingsSyncStatusDeviceOnly.
  ///
  /// In en, this message translates to:
  /// **'This device only'**
  String get settingsSyncStatusDeviceOnly;

  /// No description provided for @settingsSyncStatusSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get settingsSyncStatusSyncing;

  /// No description provided for @settingsOverridesList.
  ///
  /// In en, this message translates to:
  /// **'Chats with a different setting: {chats}'**
  String settingsOverridesList(Object chats);

  /// No description provided for @settingsOverridesResetAll.
  ///
  /// In en, this message translates to:
  /// **'Reset chat overrides'**
  String get settingsOverridesResetAll;

  /// No description provided for @settingsSyncFailureMessage.
  ///
  /// In en, this message translates to:
  /// **'Setting saved locally, but sync failed.'**
  String get settingsSyncFailureMessage;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get settingsThemeMode;

  /// No description provided for @settingsThemeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeModeSystem;

  /// No description provided for @settingsThemeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeModeLight;

  /// No description provided for @settingsThemeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeModeDark;

  /// No description provided for @settingsColorScheme.
  ///
  /// In en, this message translates to:
  /// **'Color scheme'**
  String get settingsColorScheme;

  /// No description provided for @settingsAppIcon.
  ///
  /// In en, this message translates to:
  /// **'App icon'**
  String get settingsAppIcon;

  /// No description provided for @settingsAppIconWhiteOnBlack.
  ///
  /// In en, this message translates to:
  /// **'White on black'**
  String get settingsAppIconWhiteOnBlack;

  /// No description provided for @settingsAppIconBlackOnWhite.
  ///
  /// In en, this message translates to:
  /// **'Black on white'**
  String get settingsAppIconBlackOnWhite;

  /// No description provided for @settingsAppIconChangeFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t change the app icon.'**
  String get settingsAppIconChangeFailure;

  /// No description provided for @settingsMessageAlignment.
  ///
  /// In en, this message translates to:
  /// **'Message alignment'**
  String get settingsMessageAlignment;

  /// No description provided for @settingsMessageAlignmentAlternating.
  ///
  /// In en, this message translates to:
  /// **'Left and right'**
  String get settingsMessageAlignmentAlternating;

  /// No description provided for @settingsMessageAlignmentLeft.
  ///
  /// In en, this message translates to:
  /// **'All left'**
  String get settingsMessageAlignmentLeft;

  /// No description provided for @settingsMessageTextSize.
  ///
  /// In en, this message translates to:
  /// **'Message text size'**
  String get settingsMessageTextSize;

  /// No description provided for @settingsMessageTextSizeOption.
  ///
  /// In en, this message translates to:
  /// **'{size}px'**
  String settingsMessageTextSizeOption(int size);

  /// No description provided for @settingsColorfulAvatars.
  ///
  /// In en, this message translates to:
  /// **'Colorful avatars'**
  String get settingsColorfulAvatars;

  /// No description provided for @settingsColorfulAvatarsDescription.
  ///
  /// In en, this message translates to:
  /// **'Generate different background colors for each avatar.'**
  String get settingsColorfulAvatarsDescription;

  /// No description provided for @settingsLowMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get settingsLowMotion;

  /// No description provided for @settingsLowMotionDescription.
  ///
  /// In en, this message translates to:
  /// **'Pauses decorative animations. Also follows your system setting.'**
  String get settingsLowMotionDescription;

  /// No description provided for @settingsSyncNotices.
  ///
  /// In en, this message translates to:
  /// **'Bottom-left progress overlays'**
  String get settingsSyncNotices;

  /// No description provided for @settingsSyncNoticesDescription.
  ///
  /// In en, this message translates to:
  /// **'Background sync updates. Encryption and action feedback stays visible.'**
  String get settingsSyncNoticesDescription;

  /// No description provided for @settingsSyncNoticesAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get settingsSyncNoticesAll;

  /// No description provided for @settingsSyncNoticesErrors.
  ///
  /// In en, this message translates to:
  /// **'Errors only'**
  String get settingsSyncNoticesErrors;

  /// No description provided for @settingsSyncNoticesHidden.
  ///
  /// In en, this message translates to:
  /// **'Hide all'**
  String get settingsSyncNoticesHidden;

  /// No description provided for @settingsSectionChats.
  ///
  /// In en, this message translates to:
  /// **'Chat preferences'**
  String get settingsSectionChats;

  /// No description provided for @settingsSectionEmail.
  ///
  /// In en, this message translates to:
  /// **'Email preferences'**
  String get settingsSectionEmail;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsSectionAbout;

  /// No description provided for @settingsAboutAxichat.
  ///
  /// In en, this message translates to:
  /// **'About Axichat'**
  String get settingsAboutAxichat;

  /// No description provided for @settingsAboutLegalese.
  ///
  /// In en, this message translates to:
  /// **'Copyright (C) 2025 Axichat LLC\n\nThis program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.\n\nThis program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU Affero General Public License for more details.\n\nYou should have received a copy of the GNU Affero General Public License along with this program. If not, see <https://www.gnu.org/licenses/>.'**
  String get settingsAboutLegalese;

  /// No description provided for @settingsTermsLabel.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get settingsTermsLabel;

  /// No description provided for @settingsPrivacyLabel.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacyLabel;

  /// No description provided for @settingsLicenseAgpl.
  ///
  /// In en, this message translates to:
  /// **'AGPLv3'**
  String get settingsLicenseAgpl;

  /// No description provided for @settingsMuteAllNotifications.
  ///
  /// In en, this message translates to:
  /// **'Mute all notifications'**
  String get settingsMuteAllNotifications;

  /// No description provided for @settingsMuteAllNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Turn off chat and email notifications on this device.'**
  String get settingsMuteAllNotificationsDescription;

  /// No description provided for @settingsMuteChatNotifications.
  ///
  /// In en, this message translates to:
  /// **'Mute chat notifications'**
  String get settingsMuteChatNotifications;

  /// No description provided for @settingsMuteChatNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Stop receiving chat message notifications on this device.'**
  String get settingsMuteChatNotificationsDescription;

  /// No description provided for @settingsMuteEmailNotifications.
  ///
  /// In en, this message translates to:
  /// **'Mute email notifications'**
  String get settingsMuteEmailNotifications;

  /// No description provided for @settingsMuteEmailNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Stop receiving email message notifications on this device.'**
  String get settingsMuteEmailNotificationsDescription;

  /// No description provided for @settingsMuteNotifications.
  ///
  /// In en, this message translates to:
  /// **'Mute notifications'**
  String get settingsMuteNotifications;

  /// No description provided for @settingsMuteNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Stop receiving message notifications.'**
  String get settingsMuteNotificationsDescription;

  /// No description provided for @settingsNotificationPreviews.
  ///
  /// In en, this message translates to:
  /// **'Notification previews'**
  String get settingsNotificationPreviews;

  /// No description provided for @settingsNotificationPreviewsDescription.
  ///
  /// In en, this message translates to:
  /// **'Show message content in notifications and on the lock screen.'**
  String get settingsNotificationPreviewsDescription;

  /// No description provided for @settingsChatReadReceipts.
  ///
  /// In en, this message translates to:
  /// **'Send chat read receipts'**
  String get settingsChatReadReceipts;

  /// No description provided for @settingsChatReadReceiptsDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, opening a chat while the app is active sends read receipts for visible messages.'**
  String get settingsChatReadReceiptsDescription;

  /// No description provided for @settingsChatSendOnEnter.
  ///
  /// In en, this message translates to:
  /// **'Send chat messages on Enter'**
  String get settingsChatSendOnEnter;

  /// No description provided for @settingsChatSendOnEnterDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, pressing Enter sends chat messages. Shift+Enter inserts a new line.'**
  String get settingsChatSendOnEnterDescription;

  /// No description provided for @settingsEmailReadReceipts.
  ///
  /// In en, this message translates to:
  /// **'Send email read receipts'**
  String get settingsEmailReadReceipts;

  /// No description provided for @settingsEmailReadReceiptsDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, opening an email chat while the app is active sends read receipts (MDNs) for visible messages.'**
  String get settingsEmailReadReceiptsDescription;

  /// No description provided for @settingsEmailSenderDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Email sender name'**
  String get settingsEmailSenderDisplayName;

  /// No description provided for @settingsEmailSenderDisplayNameDescription.
  ///
  /// In en, this message translates to:
  /// **'The name recipients can see in the From field. This does not change your email address.'**
  String get settingsEmailSenderDisplayNameDescription;

  /// No description provided for @externalEmailSenderNameDefaultHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to send with just your email address.'**
  String get externalEmailSenderNameDefaultHint;

  /// No description provided for @externalEmailSenderNameSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved sender name: {displayName}'**
  String externalEmailSenderNameSaved(String displayName);

  /// No description provided for @externalEmailSenderAddressOnly.
  ///
  /// In en, this message translates to:
  /// **'Email address only'**
  String get externalEmailSenderAddressOnly;

  /// No description provided for @settingsEmailSenderDisplayNameCurrent.
  ///
  /// In en, this message translates to:
  /// **'Preferred: {displayName}'**
  String settingsEmailSenderDisplayNameCurrent(String displayName);

  /// No description provided for @settingsEmailSenderDisplayNameEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get settingsEmailSenderDisplayNameEdit;

  /// No description provided for @settingsEmailSenderDisplayNameDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Email sender name'**
  String get settingsEmailSenderDisplayNameDialogTitle;

  /// No description provided for @settingsEmailSenderDisplayNameDialogDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the sender name to use for outgoing email.'**
  String get settingsEmailSenderDisplayNameDialogDescription;

  /// No description provided for @settingsEmailSenderDisplayNamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get settingsEmailSenderDisplayNamePlaceholder;

  /// No description provided for @settingsEmailSenderDisplayNameReset.
  ///
  /// In en, this message translates to:
  /// **'Use address default'**
  String get settingsEmailSenderDisplayNameReset;

  /// No description provided for @settingsEmailSenderDisplayNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a sender name.'**
  String get settingsEmailSenderDisplayNameInvalid;

  /// No description provided for @settingsEmailSenderDisplayNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Sender names must be {max} {unit} or less.'**
  String settingsEmailSenderDisplayNameTooLong(int max, String unit);

  /// No description provided for @settingsEmailSenderDisplayNameApplyFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update the sender name. Try again.'**
  String get settingsEmailSenderDisplayNameApplyFailure;

  /// No description provided for @settingsEmailSenderDisplayNameReadFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the saved sender name.'**
  String get settingsEmailSenderDisplayNameReadFailure;

  /// No description provided for @settingsEmailSenderDisplayNameUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t confirm the save. Refresh to check the saved name.'**
  String get settingsEmailSenderDisplayNameUnconfirmed;

  /// No description provided for @settingsEmailSenderDisplayNameNotApplied.
  ///
  /// In en, this message translates to:
  /// **'Not applied'**
  String get settingsEmailSenderDisplayNameNotApplied;

  /// No description provided for @settingsEmailSendOnEnter.
  ///
  /// In en, this message translates to:
  /// **'Send email messages on Enter'**
  String get settingsEmailSendOnEnter;

  /// No description provided for @settingsEmailSendOnEnterDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, pressing Enter sends email messages. Shift+Enter inserts a new line.'**
  String get settingsEmailSendOnEnterDescription;

  /// No description provided for @settingsEmailSendConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Confirm before sending email'**
  String get settingsEmailSendConfirmation;

  /// No description provided for @settingsEmailSendConfirmationDescription.
  ///
  /// In en, this message translates to:
  /// **'Show a review prompt with recipients and body before each email send.'**
  String get settingsEmailSendConfirmationDescription;

  /// No description provided for @settingsEmailComposerWatermark.
  ///
  /// In en, this message translates to:
  /// **'Add “Sent from Axichat”'**
  String get settingsEmailComposerWatermark;

  /// No description provided for @settingsEmailComposerWatermarkDescription.
  ///
  /// In en, this message translates to:
  /// **'Start new emails with text you can edit or remove.'**
  String get settingsEmailComposerWatermarkDescription;

  /// No description provided for @settingsTypingIndicators.
  ///
  /// In en, this message translates to:
  /// **'Send typing indicators'**
  String get settingsTypingIndicators;

  /// No description provided for @settingsTypingIndicatorsDescription.
  ///
  /// In en, this message translates to:
  /// **'Let other people in a chat see when you are typing.'**
  String get settingsTypingIndicatorsDescription;

  /// No description provided for @authCustomServerTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom server'**
  String get authCustomServerTitle;

  /// No description provided for @authCustomServerDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the account domain. Leave it blank to keep the current domain. Use Reset to return to axi.im. For a custom server, enter its domain; setup steps are at https://github.com/axichat/selfhost.'**
  String get authCustomServerDescription;

  /// No description provided for @authCustomServerSignupDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter the domain for the custom server you want to sign up on. Custom servers must be set up with https://github.com/axichat/selfhost before this app can create accounts on them.'**
  String get authCustomServerSignupDescription;

  /// No description provided for @authCustomServerLinkAccounts.
  ///
  /// In en, this message translates to:
  /// **'To use an existing chat or email account, log in to Axichat, then open Settings → Account and choose Connect existing chat accounts or Connect existing email accounts.'**
  String get authCustomServerLinkAccounts;

  /// No description provided for @authCustomServerDomainOrIp.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get authCustomServerDomainOrIp;

  /// No description provided for @authCustomServerXmppLabel.
  ///
  /// In en, this message translates to:
  /// **'XMPP'**
  String get authCustomServerXmppLabel;

  /// No description provided for @authCustomServerSmtpLabel.
  ///
  /// In en, this message translates to:
  /// **'SMTP'**
  String get authCustomServerSmtpLabel;

  /// No description provided for @authCustomServerUseDns.
  ///
  /// In en, this message translates to:
  /// **'Use DNS'**
  String get authCustomServerUseDns;

  /// No description provided for @authCustomServerUseSrv.
  ///
  /// In en, this message translates to:
  /// **'Use SRV'**
  String get authCustomServerUseSrv;

  /// No description provided for @authCustomServerRequireDnssec.
  ///
  /// In en, this message translates to:
  /// **'Require DNSSEC'**
  String get authCustomServerRequireDnssec;

  /// No description provided for @authCustomServerXmppHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'XMPP host (optional)'**
  String get authCustomServerXmppHostPlaceholder;

  /// No description provided for @authCustomServerPortPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get authCustomServerPortPlaceholder;

  /// No description provided for @authCustomServerSmtpHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'SMTP host (optional)'**
  String get authCustomServerSmtpHostPlaceholder;

  /// No description provided for @authCustomServerImapHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'IMAP host (optional)'**
  String get authCustomServerImapHostPlaceholder;

  /// No description provided for @authCustomServerApiPortPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'API port'**
  String get authCustomServerApiPortPlaceholder;

  /// No description provided for @authCustomServerEmailProvisioningUrlPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Email provisioning URL (optional)'**
  String get authCustomServerEmailProvisioningUrlPlaceholder;

  /// No description provided for @authCustomServerEmailPublicTokenPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Email public token (optional)'**
  String get authCustomServerEmailPublicTokenPlaceholder;

  /// No description provided for @authCustomServerReset.
  ///
  /// In en, this message translates to:
  /// **'Reset to axi.im'**
  String get authCustomServerReset;

  /// No description provided for @authCustomServerOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open custom server settings'**
  String get authCustomServerOpenSettings;

  /// No description provided for @authCustomServerAdvancedHint.
  ///
  /// In en, this message translates to:
  /// **'Advanced server options stay hidden until you tap the username suffix.'**
  String get authCustomServerAdvancedHint;

  /// No description provided for @authUnregisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Unregister'**
  String get authUnregisterTitle;

  /// No description provided for @authUnregisterConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account?'**
  String get authUnregisterConfirmTitle;

  /// No description provided for @authUnregisterConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete your account and local data. This cannot be undone.'**
  String get authUnregisterConfirmMessage;

  /// No description provided for @authUnregisterConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get authUnregisterConfirmAction;

  /// No description provided for @authUnregisterProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for account deletion'**
  String get authUnregisterProgressLabel;

  /// No description provided for @authPasswordPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPasswordPlaceholder;

  /// No description provided for @authPasswordCurrentPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Old password'**
  String get authPasswordCurrentPlaceholder;

  /// No description provided for @authPasswordNewPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get authPasswordNewPlaceholder;

  /// No description provided for @authPasswordConfirmNewPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get authPasswordConfirmNewPlaceholder;

  /// No description provided for @authDeviceOnlyPasswordManagedChangeHint.
  ///
  /// In en, this message translates to:
  /// **'This account uses a device-managed password. Current password is not required on this device.'**
  String get authDeviceOnlyPasswordManagedChangeHint;

  /// No description provided for @authDeviceOnlyPasswordManagedDeleteHint.
  ///
  /// In en, this message translates to:
  /// **'This account uses a device-managed password. Axichat will use it automatically to confirm deletion.'**
  String get authDeviceOnlyPasswordManagedDeleteHint;

  /// No description provided for @authChangePasswordProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for password change'**
  String get authChangePasswordProgressLabel;

  /// No description provided for @authLogoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get authLogoutTitle;

  /// No description provided for @authLogoutNormal.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get authLogoutNormal;

  /// No description provided for @authLogoutNormalDescription.
  ///
  /// In en, this message translates to:
  /// **'Sign out of this account.'**
  String get authLogoutNormalDescription;

  /// No description provided for @authLogoutInProgressDescription.
  ///
  /// In en, this message translates to:
  /// **'Finishing logout. Please wait.'**
  String get authLogoutInProgressDescription;

  /// No description provided for @authLogoutBurn.
  ///
  /// In en, this message translates to:
  /// **'Burn account'**
  String get authLogoutBurn;

  /// No description provided for @authLogoutBurnDescription.
  ///
  /// In en, this message translates to:
  /// **'Sign out and clear local data for this account.'**
  String get authLogoutBurnDescription;

  /// No description provided for @chatAttachmentBlockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Attachment blocked'**
  String get chatAttachmentBlockedTitle;

  /// No description provided for @chatEmailImageBlockedLabel.
  ///
  /// In en, this message translates to:
  /// **'Images blocked'**
  String get chatEmailImageBlockedLabel;

  /// No description provided for @chatEmailImageFailedLabel.
  ///
  /// In en, this message translates to:
  /// **'Image failed'**
  String get chatEmailImageFailedLabel;

  /// No description provided for @chatEmailLoadImagesButton.
  ///
  /// In en, this message translates to:
  /// **'Load images'**
  String get chatEmailLoadImagesButton;

  /// No description provided for @chatEmailInteractiveContentBlockedLabel.
  ///
  /// In en, this message translates to:
  /// **'Interactive content blocked for safety'**
  String get chatEmailInteractiveContentBlockedLabel;

  /// No description provided for @chatEmailUnblockInteractiveContentButton.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get chatEmailUnblockInteractiveContentButton;

  /// Attribution above quoted email history, with the original sender and original timestamp including its timezone.
  ///
  /// In en, this message translates to:
  /// **'On {timestamp}, {sender} wrote:'**
  String emailReplyAttribution(String sender, String timestamp);

  /// Attribution above quoted email history when the original timestamp is unavailable.
  ///
  /// In en, this message translates to:
  /// **'{sender} wrote:'**
  String emailReplySenderAttribution(String sender);

  /// No description provided for @chatEmailExpandQuoted.
  ///
  /// In en, this message translates to:
  /// **'Expand quoted'**
  String get chatEmailExpandQuoted;

  /// No description provided for @chatEmailCollapseQuoted.
  ///
  /// In en, this message translates to:
  /// **'Collapse quoted'**
  String get chatEmailCollapseQuoted;

  /// No description provided for @chatEmailViewOriginalButton.
  ///
  /// In en, this message translates to:
  /// **'View original'**
  String get chatEmailViewOriginalButton;

  /// No description provided for @chatEmailViewingOriginalButton.
  ///
  /// In en, this message translates to:
  /// **'Viewing original'**
  String get chatEmailViewingOriginalButton;

  /// No description provided for @chatEmailOriginalContentConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'View original email?'**
  String get chatEmailOriginalContentConfirmTitle;

  /// No description provided for @chatEmailOriginalContentConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Viewing the original email uses the sender’s raw HTML. Axichat keeps scripts blocked and remote images still follow your image setting, but links and remote content can expose tracking or unsafe destinations.'**
  String get chatEmailOriginalContentConfirmMessage;

  /// No description provided for @chatEmailInlineImagesUnsupportedLabel.
  ///
  /// In en, this message translates to:
  /// **'Some inline email images cannot be shown.'**
  String get chatEmailInlineImagesUnsupportedLabel;

  /// No description provided for @chatAttachmentBlockedDescription.
  ///
  /// In en, this message translates to:
  /// **'Load attachments from unknown contacts only if you trust them. We will fetch it once you approve.'**
  String get chatAttachmentBlockedDescription;

  /// No description provided for @chatAttachmentLoad.
  ///
  /// In en, this message translates to:
  /// **'Load attachment'**
  String get chatAttachmentLoad;

  /// No description provided for @chatAttachmentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Attachment unavailable'**
  String get chatAttachmentUnavailable;

  /// No description provided for @chatAttachmentSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to send attachment.'**
  String get chatAttachmentSendFailed;

  /// No description provided for @chatAttachmentRetryUpload.
  ///
  /// In en, this message translates to:
  /// **'Retry upload'**
  String get chatAttachmentRetryUpload;

  /// No description provided for @chatAttachmentRemoveAttachment.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get chatAttachmentRemoveAttachment;

  /// No description provided for @chatAttachmentStatusUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading attachment…'**
  String get chatAttachmentStatusUploading;

  /// No description provided for @chatAttachmentStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get chatAttachmentStatusQueued;

  /// No description provided for @chatAttachmentStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get chatAttachmentStatusFailed;

  /// No description provided for @chatAttachmentLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading attachment'**
  String get chatAttachmentLoading;

  /// No description provided for @chatAttachmentLoadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Loading {percent}'**
  String chatAttachmentLoadingProgress(Object percent);

  /// No description provided for @chatAttachmentDownload.
  ///
  /// In en, this message translates to:
  /// **'Download attachment'**
  String get chatAttachmentDownload;

  /// No description provided for @commonDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get commonDownload;

  /// No description provided for @chatAttachmentPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get chatAttachmentPreview;

  /// No description provided for @attachmentPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable for this file.'**
  String get attachmentPreviewUnavailable;

  /// No description provided for @chatAttachmentDownloadAndPreview.
  ///
  /// In en, this message translates to:
  /// **'Download and preview'**
  String get chatAttachmentDownloadAndPreview;

  /// No description provided for @chatAttachmentDownloadAndOpen.
  ///
  /// In en, this message translates to:
  /// **'Download and open'**
  String get chatAttachmentDownloadAndOpen;

  /// No description provided for @chatAttachmentDownloadAndSave.
  ///
  /// In en, this message translates to:
  /// **'Download and save'**
  String get chatAttachmentDownloadAndSave;

  /// No description provided for @chatAttachmentDownloadAndShare.
  ///
  /// In en, this message translates to:
  /// **'Download and share'**
  String get chatAttachmentDownloadAndShare;

  /// No description provided for @chatAttachmentExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Save attachment?'**
  String get chatAttachmentExportTitle;

  /// No description provided for @chatAttachmentExportMessage.
  ///
  /// In en, this message translates to:
  /// **'This will copy the attachment to shared storage. Exports are unencrypted and may be readable by other apps. Continue?'**
  String get chatAttachmentExportMessage;

  /// No description provided for @chatAttachmentExportConfirm.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get chatAttachmentExportConfirm;

  /// No description provided for @chatAttachmentExportCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get chatAttachmentExportCancel;

  /// No description provided for @chatMediaMetadataWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Media may include metadata'**
  String get chatMediaMetadataWarningTitle;

  /// No description provided for @chatMediaMetadataWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Photos and videos can include location and device details. Continue?'**
  String get chatMediaMetadataWarningMessage;

  /// No description provided for @chatNotificationPreviewOptionInherit.
  ///
  /// In en, this message translates to:
  /// **'Use app setting'**
  String get chatNotificationPreviewOptionInherit;

  /// No description provided for @chatNotificationPreviewOptionShow.
  ///
  /// In en, this message translates to:
  /// **'Always show previews'**
  String get chatNotificationPreviewOptionShow;

  /// No description provided for @chatNotificationPreviewOptionHide.
  ///
  /// In en, this message translates to:
  /// **'Always hide previews'**
  String get chatNotificationPreviewOptionHide;

  /// No description provided for @chatNotificationBehaviorOptionInherit.
  ///
  /// In en, this message translates to:
  /// **'Inherit global'**
  String get chatNotificationBehaviorOptionInherit;

  /// No description provided for @chatNotificationBehaviorOptionMute.
  ///
  /// In en, this message translates to:
  /// **'Mute this chat'**
  String get chatNotificationBehaviorOptionMute;

  /// No description provided for @chatNotificationBehaviorOptionAlwaysNotify.
  ///
  /// In en, this message translates to:
  /// **'Always notify this chat'**
  String get chatNotificationBehaviorOptionAlwaysNotify;

  /// No description provided for @chatSettingInheritOption.
  ///
  /// In en, this message translates to:
  /// **'Inherit ({value})'**
  String chatSettingInheritOption(Object value);

  /// No description provided for @chatSettingStateOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get chatSettingStateOn;

  /// No description provided for @chatSettingStateOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get chatSettingStateOff;

  /// No description provided for @chatAttachmentUnavailableDevice.
  ///
  /// In en, this message translates to:
  /// **'Attachment is no longer available on this device'**
  String get chatAttachmentUnavailableDevice;

  /// No description provided for @chatAttachmentInvalidLink.
  ///
  /// In en, this message translates to:
  /// **'Invalid attachment link'**
  String get chatAttachmentInvalidLink;

  /// No description provided for @chatAttachmentOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open {target}'**
  String chatAttachmentOpenFailed(Object target);

  /// No description provided for @chatAttachmentTypeMismatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Attachment type mismatch'**
  String get chatAttachmentTypeMismatchTitle;

  /// No description provided for @chatAttachmentTypeMismatchMessage.
  ///
  /// In en, this message translates to:
  /// **'This attachment says it is {declared}, but the file looks like {detected}. Opening it could be unsafe. Continue?'**
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected);

  /// No description provided for @chatAttachmentTypeMismatchConfirm.
  ///
  /// In en, this message translates to:
  /// **'Open anyway'**
  String get chatAttachmentTypeMismatchConfirm;

  /// No description provided for @chatAttachmentHighRiskTitle.
  ///
  /// In en, this message translates to:
  /// **'Potentially unsafe file'**
  String get chatAttachmentHighRiskTitle;

  /// No description provided for @chatAttachmentHighRiskMessage.
  ///
  /// In en, this message translates to:
  /// **'This file type can be dangerous to open. We recommend saving it and scanning it before opening. Continue?'**
  String get chatAttachmentHighRiskMessage;

  /// No description provided for @chatAttachmentUnknownSize.
  ///
  /// In en, this message translates to:
  /// **'Unknown size'**
  String get chatAttachmentUnknownSize;

  /// No description provided for @chatAttachmentOnThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get chatAttachmentOnThisDevice;

  /// No description provided for @chatAttachmentNotDownloadedYet.
  ///
  /// In en, this message translates to:
  /// **'Not downloaded yet'**
  String get chatAttachmentNotDownloadedYet;

  /// No description provided for @chatAttachmentErrorTooltip.
  ///
  /// In en, this message translates to:
  /// **'{message} ({fileName})'**
  String chatAttachmentErrorTooltip(Object message, Object fileName);

  /// No description provided for @chatAttachmentMenuHint.
  ///
  /// In en, this message translates to:
  /// **'Open menu for actions.'**
  String get chatAttachmentMenuHint;

  /// No description provided for @accessibilityActionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Accessibility actions'**
  String get accessibilityActionsLabel;

  /// No description provided for @accessibilityActionsShortcutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Accessibility actions ({shortcut})'**
  String accessibilityActionsShortcutTooltip(Object shortcut);

  /// No description provided for @shorebirdUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available: log out and restart the app'**
  String get shorebirdUpdateAvailable;

  /// No description provided for @updatePromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updatePromptTitle;

  /// No description provided for @updatePromptStoreMessage.
  ///
  /// In en, this message translates to:
  /// **'A newer version of Axichat is available. Update now to install the latest version.'**
  String get updatePromptStoreMessage;

  /// No description provided for @updatePromptStoreMessageVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} of Axichat is available. Update now to install the latest version.'**
  String updatePromptStoreMessageVersion(String version);

  /// No description provided for @updatePromptPatchReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Patch ready'**
  String get updatePromptPatchReadyTitle;

  /// No description provided for @updatePromptPatchReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'The latest Axichat patch is ready. Restart the app to apply it.'**
  String get updatePromptPatchReadyMessage;

  /// No description provided for @updateStatusStoreAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateStatusStoreAvailable;

  /// No description provided for @updateStatusStoreAvailableVersion.
  ///
  /// In en, this message translates to:
  /// **'Update available: v{version}'**
  String updateStatusStoreAvailableVersion(String version);

  /// No description provided for @updateStatusPatchReady.
  ///
  /// In en, this message translates to:
  /// **'Patch ready: restart app to apply it'**
  String get updateStatusPatchReady;

  /// No description provided for @updateStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'Update in progress.'**
  String get updateStatusInProgress;

  /// No description provided for @updateActionShowStatus.
  ///
  /// In en, this message translates to:
  /// **'Show update status'**
  String get updateActionShowStatus;

  /// No description provided for @updateActionUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateActionUpdate;

  /// No description provided for @updateActionLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateActionLater;

  /// No description provided for @updateActionOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get updateActionOk;

  /// No description provided for @updateActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start the update.'**
  String get updateActionFailed;

  /// No description provided for @updateActionOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the update page.'**
  String get updateActionOpenFailed;

  /// No description provided for @updateActionDeclined.
  ///
  /// In en, this message translates to:
  /// **'Update was declined.'**
  String get updateActionDeclined;

  /// No description provided for @calendarEditTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit task'**
  String get calendarEditTaskTitle;

  /// No description provided for @calendarEditUnsavedChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get calendarEditUnsavedChangesTitle;

  /// No description provided for @calendarEditUnsavedChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'Save changes before closing this task?'**
  String get calendarEditUnsavedChangesMessage;

  /// No description provided for @calendarEditDiscardChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get calendarEditDiscardChanges;

  /// No description provided for @calendarDateTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Date & time'**
  String get calendarDateTimeLabel;

  /// No description provided for @calendarSelectDate.
  ///
  /// In en, this message translates to:
  /// **'Select date'**
  String get calendarSelectDate;

  /// No description provided for @calendarSelectTime.
  ///
  /// In en, this message translates to:
  /// **'Select time'**
  String get calendarSelectTime;

  /// No description provided for @calendarDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get calendarDurationLabel;

  /// No description provided for @calendarSelectDuration.
  ///
  /// In en, this message translates to:
  /// **'Select duration'**
  String get calendarSelectDuration;

  /// No description provided for @calendarCriticalPathRepeatConflict.
  ///
  /// In en, this message translates to:
  /// **'Tasks in a critical path can’t repeat. Turn off Repeat or remove the task from all active paths.'**
  String get calendarCriticalPathRepeatConflict;

  /// No description provided for @calendarAddToCriticalPath.
  ///
  /// In en, this message translates to:
  /// **'Add to critical path'**
  String get calendarAddToCriticalPath;

  /// No description provided for @calendarNoCriticalPathMembership.
  ///
  /// In en, this message translates to:
  /// **'Not in any critical paths'**
  String get calendarNoCriticalPathMembership;

  /// No description provided for @calendarGuestTitle.
  ///
  /// In en, this message translates to:
  /// **'Guest calendar'**
  String get calendarGuestTitle;

  /// No description provided for @calendarGuestBanner.
  ///
  /// In en, this message translates to:
  /// **'Guest Mode - No Sync'**
  String get calendarGuestBanner;

  /// No description provided for @calendarGuestModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Guest mode'**
  String get calendarGuestModeLabel;

  /// No description provided for @calendarGuestModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Log in to sync tasks across devices and enable reminders.'**
  String get calendarGuestModeDescription;

  /// No description provided for @calendarNoTasksForDate.
  ///
  /// In en, this message translates to:
  /// **'No tasks for this date'**
  String get calendarNoTasksForDate;

  /// No description provided for @calendarTapToCreateTask.
  ///
  /// In en, this message translates to:
  /// **'Tap + to create a new task'**
  String get calendarTapToCreateTask;

  /// No description provided for @calendarQuickStats.
  ///
  /// In en, this message translates to:
  /// **'Quick stats'**
  String get calendarQuickStats;

  /// No description provided for @calendarDueReminders.
  ///
  /// In en, this message translates to:
  /// **'Due reminders'**
  String get calendarDueReminders;

  /// No description provided for @calendarNextTaskLabel.
  ///
  /// In en, this message translates to:
  /// **'Next task'**
  String get calendarNextTaskLabel;

  /// No description provided for @calendarNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get calendarNone;

  /// No description provided for @calendarViewLabel.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get calendarViewLabel;

  /// No description provided for @calendarViewDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get calendarViewDay;

  /// No description provided for @calendarBackToDayView.
  ///
  /// In en, this message translates to:
  /// **'Back to day view'**
  String get calendarBackToDayView;

  /// No description provided for @calendarViewWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get calendarViewWeek;

  /// No description provided for @calendarViewMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get calendarViewMonth;

  /// No description provided for @calendarPreviousDate.
  ///
  /// In en, this message translates to:
  /// **'Previous date'**
  String get calendarPreviousDate;

  /// No description provided for @calendarNextDate.
  ///
  /// In en, this message translates to:
  /// **'Next date'**
  String get calendarNextDate;

  /// No description provided for @calendarPreviousUnit.
  ///
  /// In en, this message translates to:
  /// **'Previous {unit}'**
  String calendarPreviousUnit(Object unit);

  /// No description provided for @calendarNextUnit.
  ///
  /// In en, this message translates to:
  /// **'Next {unit}'**
  String calendarNextUnit(Object unit);

  /// No description provided for @calendarToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get calendarToday;

  /// No description provided for @calendarUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get calendarUndo;

  /// No description provided for @calendarRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get calendarRedo;

  /// No description provided for @calendarOpeningCreator.
  ///
  /// In en, this message translates to:
  /// **'Opening task creator...'**
  String get calendarOpeningCreator;

  /// No description provided for @calendarWeekOf.
  ///
  /// In en, this message translates to:
  /// **'Week of {date}'**
  String calendarWeekOf(Object date);

  /// No description provided for @calendarStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get calendarStatusCompleted;

  /// No description provided for @calendarStatusOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get calendarStatusOverdue;

  /// No description provided for @calendarStatusDueSoon.
  ///
  /// In en, this message translates to:
  /// **'Due soon'**
  String get calendarStatusDueSoon;

  /// No description provided for @calendarStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get calendarStatusPending;

  /// No description provided for @calendarTaskCompletedMessage.
  ///
  /// In en, this message translates to:
  /// **'Task completed!'**
  String get calendarTaskCompletedMessage;

  /// No description provided for @calendarTaskUpdatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Task updated!'**
  String get calendarTaskUpdatedMessage;

  /// No description provided for @calendarErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get calendarErrorTitle;

  /// No description provided for @calendarErrorTaskNotFound.
  ///
  /// In en, this message translates to:
  /// **'Task not found'**
  String get calendarErrorTaskNotFound;

  /// No description provided for @calendarErrorTitleEmpty.
  ///
  /// In en, this message translates to:
  /// **'Title cannot be empty'**
  String get calendarErrorTitleEmpty;

  /// No description provided for @calendarErrorTitleTooLong.
  ///
  /// In en, this message translates to:
  /// **'Title too long'**
  String get calendarErrorTitleTooLong;

  /// No description provided for @calendarErrorDescriptionTooLong.
  ///
  /// In en, this message translates to:
  /// **'Description too long'**
  String get calendarErrorDescriptionTooLong;

  /// No description provided for @calendarErrorInputInvalid.
  ///
  /// In en, this message translates to:
  /// **'Input invalid'**
  String get calendarErrorInputInvalid;

  /// No description provided for @calendarErrorAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to add task'**
  String get calendarErrorAddFailed;

  /// No description provided for @calendarErrorUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update task'**
  String get calendarErrorUpdateFailed;

  /// No description provided for @calendarErrorDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete task'**
  String get calendarErrorDeleteFailed;

  /// No description provided for @calendarErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get calendarErrorNetwork;

  /// No description provided for @calendarErrorStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage error'**
  String get calendarErrorStorage;

  /// No description provided for @calendarErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get calendarErrorUnknown;

  /// No description provided for @commonConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get commonConfirm;

  /// No description provided for @commonOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get commonOpen;

  /// No description provided for @commonSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get commonSelect;

  /// No description provided for @commonExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get commonExport;

  /// No description provided for @commonFavorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get commonFavorite;

  /// No description provided for @commonUnfavorite.
  ///
  /// In en, this message translates to:
  /// **'Unfavorite'**
  String get commonUnfavorite;

  /// No description provided for @commonArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get commonArchive;

  /// No description provided for @commonUnarchive.
  ///
  /// In en, this message translates to:
  /// **'Unarchive'**
  String get commonUnarchive;

  /// No description provided for @commonShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get commonShow;

  /// No description provided for @chatMessageViewHtmlAction.
  ///
  /// In en, this message translates to:
  /// **'Show HTML'**
  String get chatMessageViewHtmlAction;

  /// No description provided for @chatMessageShowTextAction.
  ///
  /// In en, this message translates to:
  /// **'Show text'**
  String get chatMessageShowTextAction;

  /// No description provided for @commonHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get commonHide;

  /// No description provided for @blocklistBlockUser.
  ///
  /// In en, this message translates to:
  /// **'Block user'**
  String get blocklistBlockUser;

  /// No description provided for @blocklistWaitingForUnblock.
  ///
  /// In en, this message translates to:
  /// **'Awaiting unblock'**
  String get blocklistWaitingForUnblock;

  /// No description provided for @blocklistUnblockAll.
  ///
  /// In en, this message translates to:
  /// **'Unblock all'**
  String get blocklistUnblockAll;

  /// No description provided for @blocklistUnblock.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get blocklistUnblock;

  /// No description provided for @blocklistBlock.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get blocklistBlock;

  /// No description provided for @blocklistAddTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add to blocklist'**
  String get blocklistAddTooltip;

  /// No description provided for @blocklistInvalidJid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid address.'**
  String get blocklistInvalidJid;

  /// No description provided for @blocklistBlockedStatus.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get blocklistBlockedStatus;

  /// No description provided for @blocklistBlockFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to block {address}. Try again later.'**
  String blocklistBlockFailed(Object address);

  /// No description provided for @blocklistBlockMultipleFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to block {count} addresses. Try again later.'**
  String blocklistBlockMultipleFailed(Object count);

  /// No description provided for @blocklistUnblockFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to unblock {address}. Try again later.'**
  String blocklistUnblockFailed(Object address);

  /// No description provided for @blocklistBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked {address}.'**
  String blocklistBlocked(Object address);

  /// No description provided for @blocklistBlockedMultiple.
  ///
  /// In en, this message translates to:
  /// **'Blocked {count} addresses.'**
  String blocklistBlockedMultiple(Object count);

  /// No description provided for @blocklistUnblocked.
  ///
  /// In en, this message translates to:
  /// **'Unblocked {address}.'**
  String blocklistUnblocked(Object address);

  /// No description provided for @blocklistChangeUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t confirm the change. Check the blocklist when this account reconnects.'**
  String get blocklistChangeUnconfirmed;

  /// No description provided for @blocklistBlockingUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Server does not support blocking.'**
  String get blocklistBlockingUnsupported;

  /// No description provided for @blocklistUnblockingUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Server does not support unblocking.'**
  String get blocklistUnblockingUnsupported;

  /// No description provided for @blocklistUnblockAllFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to unblock users. Try again later.'**
  String get blocklistUnblockAllFailed;

  /// No description provided for @blocklistUnblockAllSuccess.
  ///
  /// In en, this message translates to:
  /// **'Unblocked all.'**
  String get blocklistUnblockAllSuccess;

  /// No description provided for @mucChangeNickname.
  ///
  /// In en, this message translates to:
  /// **'Change nickname'**
  String get mucChangeNickname;

  /// No description provided for @mucChangeNicknameWithCurrent.
  ///
  /// In en, this message translates to:
  /// **'Change nickname (current: {current})'**
  String mucChangeNicknameWithCurrent(Object current);

  /// No description provided for @mucLeaveRoom.
  ///
  /// In en, this message translates to:
  /// **'Leave room'**
  String get mucLeaveRoom;

  /// No description provided for @mucLeaveRoomConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave room?'**
  String get mucLeaveRoomConfirmTitle;

  /// No description provided for @mucLeaveRoomConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You will leave this room and it will close locally until you join again.'**
  String get mucLeaveRoomConfirmBody;

  /// No description provided for @mucDestroyRoom.
  ///
  /// In en, this message translates to:
  /// **'Destroy room'**
  String get mucDestroyRoom;

  /// No description provided for @mucDestroyRoomConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Destroy room?'**
  String get mucDestroyRoomConfirmTitle;

  /// No description provided for @mucDestroyRoomConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the room for every member, including people who are offline.'**
  String get mucDestroyRoomConfirmBody;

  /// No description provided for @mucNoMembers.
  ///
  /// In en, this message translates to:
  /// **'No members yet'**
  String get mucNoMembers;

  /// No description provided for @mucInviteUsers.
  ///
  /// In en, this message translates to:
  /// **'Invite users'**
  String get mucInviteUsers;

  /// No description provided for @mucSendInvites.
  ///
  /// In en, this message translates to:
  /// **'Send invites'**
  String get mucSendInvites;

  /// No description provided for @mucInviteEligibleRecipientsOnly.
  ///
  /// In en, this message translates to:
  /// **'Only 1:1 XMPP contacts on your account’s domain can be invited to rooms.'**
  String get mucInviteEligibleRecipientsOnly;

  /// No description provided for @mucChangeNicknameTitle.
  ///
  /// In en, this message translates to:
  /// **'Change nickname'**
  String get mucChangeNicknameTitle;

  /// No description provided for @mucEnterNicknamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter a nickname'**
  String get mucEnterNicknamePlaceholder;

  /// No description provided for @mucUpdateNickname.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get mucUpdateNickname;

  /// No description provided for @mucMembersTitle.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get mucMembersTitle;

  /// No description provided for @mucMemberListMayBeIncomplete.
  ///
  /// In en, this message translates to:
  /// **'This list may be incomplete. Some room members can be hidden by the server or by your room role.'**
  String get mucMemberListMayBeIncomplete;

  /// No description provided for @mucEditAvatar.
  ///
  /// In en, this message translates to:
  /// **'Edit room avatar'**
  String get mucEditAvatar;

  /// No description provided for @mucAvatarMenuDescription.
  ///
  /// In en, this message translates to:
  /// **'Room members will see this avatar.'**
  String get mucAvatarMenuDescription;

  /// No description provided for @mucInviteUser.
  ///
  /// In en, this message translates to:
  /// **'Invite user'**
  String get mucInviteUser;

  /// No description provided for @mucSectionOwners.
  ///
  /// In en, this message translates to:
  /// **'Owners'**
  String get mucSectionOwners;

  /// No description provided for @mucSectionAdmins.
  ///
  /// In en, this message translates to:
  /// **'Admins'**
  String get mucSectionAdmins;

  /// No description provided for @mucSectionModerators.
  ///
  /// In en, this message translates to:
  /// **'Moderators'**
  String get mucSectionModerators;

  /// No description provided for @mucSectionMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get mucSectionMembers;

  /// No description provided for @mucSectionParticipants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get mucSectionParticipants;

  /// No description provided for @mucSectionVisitors.
  ///
  /// In en, this message translates to:
  /// **'Visitors'**
  String get mucSectionVisitors;

  /// No description provided for @mucRoleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get mucRoleOwner;

  /// No description provided for @mucRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get mucRoleAdmin;

  /// No description provided for @mucRoleMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get mucRoleMember;

  /// No description provided for @mucRoleParticipant.
  ///
  /// In en, this message translates to:
  /// **'Participant'**
  String get mucRoleParticipant;

  /// No description provided for @mucRoleVisitor.
  ///
  /// In en, this message translates to:
  /// **'Visitor'**
  String get mucRoleVisitor;

  /// No description provided for @mucRoleModerator.
  ///
  /// In en, this message translates to:
  /// **'Moderator'**
  String get mucRoleModerator;

  /// No description provided for @mucActionOpenChat.
  ///
  /// In en, this message translates to:
  /// **'Open DM'**
  String get mucActionOpenChat;

  /// No description provided for @mucActionKick.
  ///
  /// In en, this message translates to:
  /// **'Kick'**
  String get mucActionKick;

  /// No description provided for @mucActionBan.
  ///
  /// In en, this message translates to:
  /// **'Ban'**
  String get mucActionBan;

  /// No description provided for @mucActionMakeMember.
  ///
  /// In en, this message translates to:
  /// **'Make member'**
  String get mucActionMakeMember;

  /// No description provided for @mucActionMakeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Make admin'**
  String get mucActionMakeAdmin;

  /// No description provided for @mucActionMakeOwner.
  ///
  /// In en, this message translates to:
  /// **'Make owner'**
  String get mucActionMakeOwner;

  /// No description provided for @mucActionGrantModerator.
  ///
  /// In en, this message translates to:
  /// **'Grant moderator'**
  String get mucActionGrantModerator;

  /// No description provided for @mucActionRevokeModerator.
  ///
  /// In en, this message translates to:
  /// **'Revoke moderator'**
  String get mucActionRevokeModerator;

  /// No description provided for @chatsEmptyList.
  ///
  /// In en, this message translates to:
  /// **'No chats yet'**
  String get chatsEmptyList;

  /// No description provided for @chatsDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete {chatTitle} and its messages from this device? Any emails will also be removed from your mailbox. Copies on other devices may remain.'**
  String chatsDeleteConfirmMessage(Object chatTitle);

  /// No description provided for @chatsDeleteMessagesOption.
  ///
  /// In en, this message translates to:
  /// **'Also delete messages'**
  String get chatsDeleteMessagesOption;

  /// No description provided for @chatsDeleteSuccess.
  ///
  /// In en, this message translates to:
  /// **'Chat deleted.'**
  String get chatsDeleteSuccess;

  /// No description provided for @chatsExportNoContent.
  ///
  /// In en, this message translates to:
  /// **'No text content to export'**
  String get chatsExportNoContent;

  /// No description provided for @chatsExportShareText.
  ///
  /// In en, this message translates to:
  /// **'Chat export from Axichat'**
  String get chatsExportShareText;

  /// No description provided for @chatsExportShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Chat with {chatTitle}'**
  String chatsExportShareSubject(Object chatTitle);

  /// No description provided for @chatsExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Chat exported'**
  String get chatsExportSuccess;

  /// No description provided for @chatsExportIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Export saved with warnings'**
  String get chatsExportIncomplete;

  /// No description provided for @chatsExportIncompleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Some email content or attachments were not included; see warnings.txt in the ZIP.'**
  String get chatsExportIncompleteMessage;

  /// No description provided for @chatsExportFailure.
  ///
  /// In en, this message translates to:
  /// **'Unable to export chat'**
  String get chatsExportFailure;

  /// No description provided for @chatExportWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Export chat history'**
  String get chatExportWarningTitle;

  /// No description provided for @chatExportWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Chat exports are unencrypted and may be readable by other apps or cloud services.'**
  String get chatExportWarningMessage;

  /// No description provided for @chatsArchivedRestored.
  ///
  /// In en, this message translates to:
  /// **'Chat restored'**
  String get chatsArchivedRestored;

  /// No description provided for @chatsArchivedHint.
  ///
  /// In en, this message translates to:
  /// **'Chat archived (Settings → Archived chats)'**
  String get chatsArchivedHint;

  /// No description provided for @chatsVisibleNotice.
  ///
  /// In en, this message translates to:
  /// **'Chat is visible again'**
  String get chatsVisibleNotice;

  /// No description provided for @chatsHiddenNotice.
  ///
  /// In en, this message translates to:
  /// **'Chat hidden (use filter to reveal)'**
  String get chatsHiddenNotice;

  /// No description provided for @chatsUnreadLabel.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0 {No unread messages} one {# unread message} other {# unread messages}}'**
  String chatsUnreadLabel(num count);

  /// No description provided for @chatsSemanticsUnselectHint.
  ///
  /// In en, this message translates to:
  /// **'Press to unselect chat'**
  String get chatsSemanticsUnselectHint;

  /// No description provided for @chatsSemanticsSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Press to select chat'**
  String get chatsSemanticsSelectHint;

  /// No description provided for @chatsSemanticsOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Press to open chat'**
  String get chatsSemanticsOpenHint;

  /// No description provided for @chatsHideActions.
  ///
  /// In en, this message translates to:
  /// **'Hide chat actions'**
  String get chatsHideActions;

  /// No description provided for @chatsShowActions.
  ///
  /// In en, this message translates to:
  /// **'Show chat actions'**
  String get chatsShowActions;

  /// No description provided for @chatsSelectedLabel.
  ///
  /// In en, this message translates to:
  /// **'Chat selected'**
  String get chatsSelectedLabel;

  /// No description provided for @chatsSelectLabel.
  ///
  /// In en, this message translates to:
  /// **'Select chat'**
  String get chatsSelectLabel;

  /// No description provided for @chatsExportFileLabel.
  ///
  /// In en, this message translates to:
  /// **'chats'**
  String get chatsExportFileLabel;

  /// No description provided for @chatSelectionExportEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No messages to export'**
  String get chatSelectionExportEmptyTitle;

  /// No description provided for @chatSelectionExportEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Select chats with text content'**
  String get chatSelectionExportEmptyMessage;

  /// No description provided for @chatSelectionExportShareText.
  ///
  /// In en, this message translates to:
  /// **'Chat exports from Axichat'**
  String get chatSelectionExportShareText;

  /// No description provided for @chatSelectionExportShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat chats export'**
  String get chatSelectionExportShareSubject;

  /// No description provided for @chatSelectionExportReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Export saved'**
  String get chatSelectionExportReadyTitle;

  /// No description provided for @chatSelectionExportReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Saved # chat} other {Saved # chats}}'**
  String chatSelectionExportReadyMessage(num count);

  /// No description provided for @chatSelectionExportFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Export failed'**
  String get chatSelectionExportFailedTitle;

  /// No description provided for @chatSelectionExportFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Unable to export selected chats'**
  String get chatSelectionExportFailedMessage;

  /// No description provided for @chatSelectionDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete chats?'**
  String get chatSelectionDeleteConfirmTitle;

  /// No description provided for @chatSelectionDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Delete 1 chat and its messages from this device? This also deletes email from your mailbox. Copies on other devices may remain.} other {Delete # chats and their messages from this device? This also deletes email from your mailbox. Copies on other devices may remain.}}'**
  String chatSelectionDeleteConfirmMessage(num count);

  /// No description provided for @chatsCreateGroupChatTooltip.
  ///
  /// In en, this message translates to:
  /// **'Create group chat'**
  String get chatsCreateGroupChatTooltip;

  /// No description provided for @chatsCreateGroupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Group chat created.'**
  String get chatsCreateGroupSuccess;

  /// No description provided for @chatsCreateGroupFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not create group chat.'**
  String get chatsCreateGroupFailure;

  /// No description provided for @chatsCreateGroupAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'A group chat with that name already exists.'**
  String get chatsCreateGroupAlreadyExists;

  /// No description provided for @chatsRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed.'**
  String get chatsRefreshFailed;

  /// No description provided for @chatsRoomLabel.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get chatsRoomLabel;

  /// No description provided for @chatsCreateChatRoomTitle.
  ///
  /// In en, this message translates to:
  /// **'Create chat room'**
  String get chatsCreateChatRoomTitle;

  /// No description provided for @chatsCreateChatRoomAction.
  ///
  /// In en, this message translates to:
  /// **'Create room'**
  String get chatsCreateChatRoomAction;

  /// No description provided for @chatsRoomNamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get chatsRoomNamePlaceholder;

  /// No description provided for @chatsRoomAccountHint.
  ///
  /// In en, this message translates to:
  /// **'This group will use {account}. Linked accounts can’t create groups.'**
  String chatsRoomAccountHint(String account);

  /// No description provided for @chatsRoomNameRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Room name cannot be empty.'**
  String get chatsRoomNameRequiredError;

  /// No description provided for @chatsRoomNameInvalidCharacterError.
  ///
  /// In en, this message translates to:
  /// **'Room names cannot contain {character}.'**
  String chatsRoomNameInvalidCharacterError(Object character);

  /// No description provided for @chatUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This chat is no longer available.'**
  String get chatUnavailable;

  /// No description provided for @chatsArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get chatsArchiveTitle;

  /// No description provided for @chatsArchiveEmpty.
  ///
  /// In en, this message translates to:
  /// **'No archived chats yet'**
  String get chatsArchiveEmpty;

  /// No description provided for @calendarTileNow.
  ///
  /// In en, this message translates to:
  /// **'Now: {title}'**
  String calendarTileNow(Object title);

  /// No description provided for @calendarTileNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {title}'**
  String calendarTileNext(Object title);

  /// No description provided for @calendarTileNone.
  ///
  /// In en, this message translates to:
  /// **'No upcoming tasks'**
  String get calendarTileNone;

  /// No description provided for @calendarViewDayShort.
  ///
  /// In en, this message translates to:
  /// **'D'**
  String get calendarViewDayShort;

  /// No description provided for @calendarViewWeekShort.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get calendarViewWeekShort;

  /// No description provided for @calendarViewMonthShort.
  ///
  /// In en, this message translates to:
  /// **'M'**
  String get calendarViewMonthShort;

  /// No description provided for @calendarShowCompleted.
  ///
  /// In en, this message translates to:
  /// **'Show completed'**
  String get calendarShowCompleted;

  /// No description provided for @calendarHideCompleted.
  ///
  /// In en, this message translates to:
  /// **'Hide completed'**
  String get calendarHideCompleted;

  /// No description provided for @rosterAddTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add to roster'**
  String get rosterAddTooltip;

  /// No description provided for @rosterAddLabel.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get rosterAddLabel;

  /// No description provided for @rosterAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add contact'**
  String get rosterAddTitle;

  /// No description provided for @rosterAddedToContacts.
  ///
  /// In en, this message translates to:
  /// **'{user} added to contacts.'**
  String rosterAddedToContacts(Object user);

  /// No description provided for @rosterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No contacts yet'**
  String get rosterEmpty;

  /// No description provided for @rosterCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get rosterCompose;

  /// No description provided for @rosterRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {jid} from contacts?'**
  String rosterRemoveConfirm(Object jid);

  /// No description provided for @rosterInvitesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No invites yet'**
  String get rosterInvitesEmpty;

  /// No description provided for @rosterRejectInviteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reject invite from {jid}?'**
  String rosterRejectInviteConfirm(Object jid);

  /// No description provided for @rosterAddContactTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add contact'**
  String get rosterAddContactTooltip;

  /// No description provided for @contactsDisplayNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get contactsDisplayNameLabel;

  /// No description provided for @contactsNewLabel.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get contactsNewLabel;

  /// No description provided for @contactsLocalOnlyLabel.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get contactsLocalOnlyLabel;

  /// No description provided for @contactsNoLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'This contact is no longer available.'**
  String get contactsNoLongerAvailable;

  /// No description provided for @contactsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load contacts.'**
  String get contactsLoadFailed;

  /// No description provided for @contactsDetailsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load contact details.'**
  String get contactsDetailsLoadFailed;

  /// No description provided for @contactsDetailsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get contactsDetailsSectionTitle;

  /// No description provided for @contactsFolderRoutingDetailLabel.
  ///
  /// In en, this message translates to:
  /// **'Belongs in'**
  String get contactsFolderRoutingDetailLabel;

  /// No description provided for @contactsAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get contactsAddressLabel;

  /// No description provided for @contactsShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all contacts'**
  String get contactsShowAll;

  /// No description provided for @contactsStoredLabel.
  ///
  /// In en, this message translates to:
  /// **'Stored'**
  String get contactsStoredLabel;

  /// No description provided for @contactsChatContactLabel.
  ///
  /// In en, this message translates to:
  /// **'Chat contact'**
  String get contactsChatContactLabel;

  /// No description provided for @contactsEmailContactLabel.
  ///
  /// In en, this message translates to:
  /// **'Email contact'**
  String get contactsEmailContactLabel;

  /// No description provided for @contactsMessagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get contactsMessagesLabel;

  /// No description provided for @contactsEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get contactsEmailLabel;

  /// No description provided for @contactsMessagesNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Messages name'**
  String get contactsMessagesNameLabel;

  /// No description provided for @contactsEmailNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Email name'**
  String get contactsEmailNameLabel;

  /// No description provided for @contactsGivenNameLabel.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get contactsGivenNameLabel;

  /// No description provided for @contactsAdditionalNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Middle name'**
  String get contactsAdditionalNameLabel;

  /// No description provided for @contactsFamilyNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get contactsFamilyNameLabel;

  /// No description provided for @contactsPrefixLabel.
  ///
  /// In en, this message translates to:
  /// **'Prefix'**
  String get contactsPrefixLabel;

  /// No description provided for @contactsSuffixLabel.
  ///
  /// In en, this message translates to:
  /// **'Suffix'**
  String get contactsSuffixLabel;

  /// No description provided for @contactsNicknameLabel.
  ///
  /// In en, this message translates to:
  /// **'Nickname'**
  String get contactsNicknameLabel;

  /// No description provided for @contactsOrganizationLabel.
  ///
  /// In en, this message translates to:
  /// **'Organization'**
  String get contactsOrganizationLabel;

  /// No description provided for @contactsBirthdayLabel.
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get contactsBirthdayLabel;

  /// No description provided for @contactsAnniversaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Anniversary'**
  String get contactsAnniversaryLabel;

  /// No description provided for @contactsEmailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Email addresses'**
  String get contactsEmailsLabel;

  /// No description provided for @contactsXmppAddressesLabel.
  ///
  /// In en, this message translates to:
  /// **'Chat addresses'**
  String get contactsXmppAddressesLabel;

  /// No description provided for @contactsPhonesLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone numbers'**
  String get contactsPhonesLabel;

  /// No description provided for @contactsUrlsLabel.
  ///
  /// In en, this message translates to:
  /// **'Websites'**
  String get contactsUrlsLabel;

  /// No description provided for @contactsPostalAddressesLabel.
  ///
  /// In en, this message translates to:
  /// **'Addresses'**
  String get contactsPostalAddressesLabel;

  /// No description provided for @contactsNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get contactsNoteLabel;

  /// No description provided for @contactsOnePerLineHint.
  ///
  /// In en, this message translates to:
  /// **'One per line'**
  String get contactsOnePerLineHint;

  /// No description provided for @contactsDateValueHint.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD'**
  String get contactsDateValueHint;

  /// No description provided for @contactsOpenChat.
  ///
  /// In en, this message translates to:
  /// **'Open chat'**
  String get contactsOpenChat;

  /// No description provided for @contactsComposeEmail.
  ///
  /// In en, this message translates to:
  /// **'Compose email'**
  String get contactsComposeEmail;

  /// No description provided for @contactsEmailUnavailableLabel.
  ///
  /// In en, this message translates to:
  /// **'Email is unavailable right now.'**
  String get contactsEmailUnavailableLabel;

  /// No description provided for @contactsRemoveContactLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove contact'**
  String get contactsRemoveContactLabel;

  /// No description provided for @contactsRemoveContactConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {jid} from contacts?'**
  String contactsRemoveContactConfirm(Object jid);

  /// No description provided for @contactsRemoveXmppLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove chat contact'**
  String get contactsRemoveXmppLabel;

  /// No description provided for @contactsRemoveEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove email contact'**
  String get contactsRemoveEmailLabel;

  /// No description provided for @contactsRemoveEmailConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {jid} from email contacts?'**
  String contactsRemoveEmailConfirm(Object jid);

  /// No description provided for @jidInputPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'john@axi.im'**
  String get jidInputPlaceholder;

  /// No description provided for @jidInputInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid address.'**
  String get jidInputInvalid;

  /// No description provided for @sessionCapabilityChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get sessionCapabilityChat;

  /// No description provided for @sessionCapabilityEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get sessionCapabilityEmail;

  /// No description provided for @sessionCapabilityStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get sessionCapabilityStatusConnected;

  /// No description provided for @sessionCapabilityStatusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get sessionCapabilityStatusConnecting;

  /// No description provided for @sessionCapabilityStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get sessionCapabilityStatusError;

  /// No description provided for @sessionCapabilityStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get sessionCapabilityStatusOffline;

  /// No description provided for @sessionCapabilityStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get sessionCapabilityStatusOff;

  /// No description provided for @sessionCapabilityStatusSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get sessionCapabilityStatusSyncing;

  /// No description provided for @emailSyncMessageSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing email...'**
  String get emailSyncMessageSyncing;

  /// No description provided for @emailSyncMessageConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to email servers...'**
  String get emailSyncMessageConnecting;

  /// No description provided for @emailSyncMessageDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from email servers.'**
  String get emailSyncMessageDisconnected;

  /// No description provided for @emailSyncMessageGroupMembershipChanged.
  ///
  /// In en, this message translates to:
  /// **'Email group membership changed. Try reopening the chat.'**
  String get emailSyncMessageGroupMembershipChanged;

  /// No description provided for @emailSyncMessageHistorySyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing email history...'**
  String get emailSyncMessageHistorySyncing;

  /// No description provided for @emailSyncMessageRetrying.
  ///
  /// In en, this message translates to:
  /// **'Email sync will retry shortly...'**
  String get emailSyncMessageRetrying;

  /// No description provided for @emailSyncMessageRefreshing.
  ///
  /// In en, this message translates to:
  /// **'Refreshing email sync after interruption…'**
  String get emailSyncMessageRefreshing;

  /// No description provided for @emailSyncMessageRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Email sync could not refresh. Try reopening the app.'**
  String get emailSyncMessageRefreshFailed;

  /// No description provided for @authChangePasswordPending.
  ///
  /// In en, this message translates to:
  /// **'Updating password...'**
  String get authChangePasswordPending;

  /// No description provided for @authEndpointAdvancedHint.
  ///
  /// In en, this message translates to:
  /// **'Advanced options'**
  String get authEndpointAdvancedHint;

  /// No description provided for @authEndpointApiPortPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'API port'**
  String get authEndpointApiPortPlaceholder;

  /// No description provided for @authEndpointDescription.
  ///
  /// In en, this message translates to:
  /// **'Configure XMPP/SMTP endpoints for this account.'**
  String get authEndpointDescription;

  /// No description provided for @authEndpointDomainPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get authEndpointDomainPlaceholder;

  /// No description provided for @authEndpointPortPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get authEndpointPortPlaceholder;

  /// No description provided for @authEndpointRequireDnssecLabel.
  ///
  /// In en, this message translates to:
  /// **'Require DNSSEC'**
  String get authEndpointRequireDnssecLabel;

  /// No description provided for @authEndpointReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get authEndpointReset;

  /// No description provided for @authEndpointSmtpHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'SMTP host'**
  String get authEndpointSmtpHostPlaceholder;

  /// No description provided for @authEndpointSmtpLabel.
  ///
  /// In en, this message translates to:
  /// **'SMTP'**
  String get authEndpointSmtpLabel;

  /// No description provided for @authEndpointTitle.
  ///
  /// In en, this message translates to:
  /// **'Endpoint configuration'**
  String get authEndpointTitle;

  /// No description provided for @authEndpointUseDnsLabel.
  ///
  /// In en, this message translates to:
  /// **'Use DNS'**
  String get authEndpointUseDnsLabel;

  /// No description provided for @authEndpointUseSrvLabel.
  ///
  /// In en, this message translates to:
  /// **'Use SRV'**
  String get authEndpointUseSrvLabel;

  /// No description provided for @authEndpointXmppHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'XMPP host'**
  String get authEndpointXmppHostPlaceholder;

  /// No description provided for @authEndpointXmppLabel.
  ///
  /// In en, this message translates to:
  /// **'XMPP'**
  String get authEndpointXmppLabel;

  /// No description provided for @authUnregisterPending.
  ///
  /// In en, this message translates to:
  /// **'Unregistering...'**
  String get authUnregisterPending;

  /// No description provided for @calendarAddTaskError.
  ///
  /// In en, this message translates to:
  /// **'Could not add task: {details}'**
  String calendarAddTaskError(Object details);

  /// No description provided for @calendarBackToCalendar.
  ///
  /// In en, this message translates to:
  /// **'Back to calendar'**
  String get calendarBackToCalendar;

  /// No description provided for @calendarLoadingMessage.
  ///
  /// In en, this message translates to:
  /// **'Loading calendar...'**
  String get calendarLoadingMessage;

  /// No description provided for @calendarCriticalPathAddTask.
  ///
  /// In en, this message translates to:
  /// **'Add task'**
  String get calendarCriticalPathAddTask;

  /// No description provided for @calendarCriticalPathAddToTitle.
  ///
  /// In en, this message translates to:
  /// **'Add to critical path'**
  String get calendarCriticalPathAddToTitle;

  /// No description provided for @calendarCriticalPathCreatePrompt.
  ///
  /// In en, this message translates to:
  /// **'Create a critical path to get started'**
  String get calendarCriticalPathCreatePrompt;

  /// No description provided for @calendarCriticalPathDragHint.
  ///
  /// In en, this message translates to:
  /// **'Drag tasks to reorder'**
  String get calendarCriticalPathDragHint;

  /// No description provided for @calendarTaskDragShowcaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Drag tasks'**
  String get calendarTaskDragShowcaseTitle;

  /// No description provided for @calendarTaskDragShowcaseDescription.
  ///
  /// In en, this message translates to:
  /// **'Drag tasks to the grid to schedule them, to lists to move or reorder them, to screen edges to change pages, or to the bottom bar to switch views.'**
  String get calendarTaskDragShowcaseDescription;

  /// No description provided for @calendarTaskDragHoldShowcaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Hold to drag'**
  String get calendarTaskDragHoldShowcaseTitle;

  /// No description provided for @calendarTaskDragHoldShowcaseDescription.
  ///
  /// In en, this message translates to:
  /// **'Hold a task to start dragging it.'**
  String get calendarTaskDragHoldShowcaseDescription;

  /// No description provided for @calendarTaskDragGridDropTipTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule task'**
  String get calendarTaskDragGridDropTipTitle;

  /// No description provided for @calendarTaskDragGridDropTipDescription.
  ///
  /// In en, this message translates to:
  /// **'Drop on the grid to schedule the task.'**
  String get calendarTaskDragGridDropTipDescription;

  /// No description provided for @calendarTaskDragListDropTipTitle.
  ///
  /// In en, this message translates to:
  /// **'Move task'**
  String get calendarTaskDragListDropTipTitle;

  /// No description provided for @calendarTaskDragListDropTipDescription.
  ///
  /// In en, this message translates to:
  /// **'Drop on a list to move or reorder the task.'**
  String get calendarTaskDragListDropTipDescription;

  /// No description provided for @calendarTaskDragPageEdgeTipTitle.
  ///
  /// In en, this message translates to:
  /// **'Change page'**
  String get calendarTaskDragPageEdgeTipTitle;

  /// No description provided for @calendarTaskDragPageEdgeTipDescription.
  ///
  /// In en, this message translates to:
  /// **'Drag to the side of the grid to change pages.'**
  String get calendarTaskDragPageEdgeTipDescription;

  /// No description provided for @calendarTaskDragBottomBarTipTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch view'**
  String get calendarTaskDragBottomBarTipTitle;

  /// No description provided for @calendarTaskDragBottomBarTipDescription.
  ///
  /// In en, this message translates to:
  /// **'Drag to the bottom bar to switch between schedule and task lists.'**
  String get calendarTaskDragBottomBarTipDescription;

  /// No description provided for @calendarCriticalPathEmptyTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks in this path yet'**
  String get calendarCriticalPathEmptyTasks;

  /// No description provided for @calendarCriticalPathNameEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get calendarCriticalPathNameEmptyError;

  /// No description provided for @calendarCriticalPathNamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Critical path name'**
  String get calendarCriticalPathNamePlaceholder;

  /// No description provided for @calendarCriticalPathNamePrompt.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get calendarCriticalPathNamePrompt;

  /// No description provided for @calendarCriticalPathTaskOrderTitle.
  ///
  /// In en, this message translates to:
  /// **'Order tasks'**
  String get calendarCriticalPathTaskOrderTitle;

  /// No description provided for @calendarCriticalPathsAll.
  ///
  /// In en, this message translates to:
  /// **'All paths'**
  String get calendarCriticalPathsAll;

  /// No description provided for @calendarCriticalPathsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No critical paths yet'**
  String get calendarCriticalPathsEmpty;

  /// No description provided for @calendarCriticalPathsNew.
  ///
  /// In en, this message translates to:
  /// **'New critical path'**
  String get calendarCriticalPathsNew;

  /// No description provided for @calendarCriticalPathRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename critical path'**
  String get calendarCriticalPathRenameTitle;

  /// No description provided for @calendarCriticalPathDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete critical path'**
  String get calendarCriticalPathDeleteTitle;

  /// No description provided for @calendarCriticalPathsTitle.
  ///
  /// In en, this message translates to:
  /// **'Critical paths'**
  String get calendarCriticalPathsTitle;

  /// No description provided for @calendarCriticalPathShareAction.
  ///
  /// In en, this message translates to:
  /// **'Share to chat'**
  String get calendarCriticalPathShareAction;

  /// No description provided for @calendarCriticalPathShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share critical path'**
  String get calendarCriticalPathShareTitle;

  /// No description provided for @calendarCriticalPathShareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send a critical path to a chat.'**
  String get calendarCriticalPathShareSubtitle;

  /// No description provided for @calendarCriticalPathShareTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Share with'**
  String get calendarCriticalPathShareTargetLabel;

  /// No description provided for @calendarCriticalPathShareButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get calendarCriticalPathShareButtonLabel;

  /// No description provided for @calendarCriticalPathShareMissingChats.
  ///
  /// In en, this message translates to:
  /// **'No chats available.'**
  String get calendarCriticalPathShareMissingChats;

  /// No description provided for @calendarCriticalPathShareMissingRecipient.
  ///
  /// In en, this message translates to:
  /// **'Select a chat to share with.'**
  String get calendarCriticalPathShareMissingRecipient;

  /// No description provided for @calendarCriticalPathShareMissingService.
  ///
  /// In en, this message translates to:
  /// **'Calendar sharing is unavailable.'**
  String get calendarCriticalPathShareMissingService;

  /// No description provided for @calendarCriticalPathShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to share critical path.'**
  String get calendarCriticalPathShareFailed;

  /// No description provided for @calendarCriticalPathShareRequiresTwoTasks.
  ///
  /// In en, this message translates to:
  /// **'A critical path needs at least two available tasks before it can be shared.'**
  String get calendarCriticalPathShareRequiresTwoTasks;

  /// No description provided for @calendarCriticalPathShareSuccess.
  ///
  /// In en, this message translates to:
  /// **'Critical path shared.'**
  String get calendarCriticalPathShareSuccess;

  /// Summary of completed tasks in a critical path.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, one {{completed} of {total} task completed in order} other {{completed} of {total} tasks completed in order}}'**
  String calendarCriticalPathProgressSummary(int completed, int total);

  /// No description provided for @calendarCriticalPathProgressHint.
  ///
  /// In en, this message translates to:
  /// **'Complete tasks in the listed order to advance'**
  String get calendarCriticalPathProgressHint;

  /// No description provided for @calendarCriticalPathProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get calendarCriticalPathProgressLabel;

  /// Progress percentage label for critical path progress.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String calendarCriticalPathProgressPercent(int percent);

  /// No description provided for @calendarCriticalPathFocus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get calendarCriticalPathFocus;

  /// No description provided for @calendarCriticalPathUnfocus.
  ///
  /// In en, this message translates to:
  /// **'Unfocus'**
  String get calendarCriticalPathUnfocus;

  /// Info toast shown when a critical path focus is active and filtering visible calendar tasks.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is focused.'**
  String calendarCriticalPathFocusedNotice(Object name);

  /// No description provided for @calendarCriticalPathCompletedLabel.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get calendarCriticalPathCompletedLabel;

  /// Status message when queuing a critical path for a draft.
  ///
  /// In en, this message translates to:
  /// **'Will add to \"{name}\" on save'**
  String calendarCriticalPathQueuedAdd(Object name);

  /// Status message when creating a critical path and queuing it.
  ///
  /// In en, this message translates to:
  /// **'Created \"{name}\" and queued'**
  String calendarCriticalPathQueuedCreate(Object name);

  /// No description provided for @calendarCriticalPathUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Critical paths are unavailable in this view.'**
  String get calendarCriticalPathUnavailable;

  /// No description provided for @calendarCriticalPathAddAfterSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Task saved but could not be added to a critical path.'**
  String get calendarCriticalPathAddAfterSaveFailed;

  /// Success message after adding tasks to a critical path.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Added to \"{name}\".} other {Added {count} tasks to \"{name}\".}}'**
  String calendarCriticalPathAddSuccess(int count, Object name);

  /// Success message after creating a critical path and adding tasks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Created \"{name}\" and added task.} other {Created \"{name}\" and added tasks.}}'**
  String calendarCriticalPathCreateSuccess(int count, Object name);

  /// Error message when adding tasks to a critical path fails.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Unable to add task to a critical path.} other {Unable to add tasks to a critical path.}}'**
  String calendarCriticalPathAddFailed(int count);

  /// Error message shown when a task is already a member of the selected critical path.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {Task already in this critical path.} other {Tasks already in this critical path.}}'**
  String calendarCriticalPathAlreadyContainsTasks(int count);

  /// No description provided for @calendarCriticalPathCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to create a critical path.'**
  String get calendarCriticalPathCreateFailed;

  /// No description provided for @calendarTaskSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search tasks'**
  String get calendarTaskSearchTitle;

  /// No description provided for @calendarTaskSearchAddToTitle.
  ///
  /// In en, this message translates to:
  /// **'Add to {name}'**
  String calendarTaskSearchAddToTitle(Object name);

  /// No description provided for @calendarTaskSearchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search titles, descriptions, locations, categories, priorities, and deadlines.'**
  String get calendarTaskSearchSubtitle;

  /// No description provided for @calendarTaskSearchAddToSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap a task to append it to the critical path order.'**
  String get calendarTaskSearchAddToSubtitle;

  /// Search query hint. Keep filter tokens (title:, desc:, etc) in English.
  ///
  /// In en, this message translates to:
  /// **'title:, desc:, location:, category:work, priority:urgent, status:done'**
  String get calendarTaskSearchHint;

  /// No description provided for @calendarTaskSearchEmptyPrompt.
  ///
  /// In en, this message translates to:
  /// **'Start typing to search tasks'**
  String get calendarTaskSearchEmptyPrompt;

  /// No description provided for @calendarTaskSearchEmptyNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching tasks'**
  String get calendarTaskSearchEmptyNoResults;

  /// Search tips. Keep filter tokens (title:, desc:, etc) in English.
  ///
  /// In en, this message translates to:
  /// **'Use filters like title:, desc:, location:, priority:critical, status:done, deadline:today.'**
  String get calendarTaskSearchEmptyHint;

  /// No description provided for @calendarTaskSearchFilterScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get calendarTaskSearchFilterScheduled;

  /// No description provided for @calendarTaskSearchFilterUnscheduled.
  ///
  /// In en, this message translates to:
  /// **'Unscheduled'**
  String get calendarTaskSearchFilterUnscheduled;

  /// No description provided for @calendarTaskSearchFilterReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get calendarTaskSearchFilterReminders;

  /// No description provided for @calendarTaskSearchFilterOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get calendarTaskSearchFilterOpen;

  /// No description provided for @calendarTaskSearchFilterCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get calendarTaskSearchFilterCompleted;

  /// No description provided for @calendarTaskSearchDueDate.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String calendarTaskSearchDueDate(Object date);

  /// No description provided for @calendarTaskSearchOverdueDate.
  ///
  /// In en, this message translates to:
  /// **'Overdue · {date}'**
  String calendarTaskSearchOverdueDate(Object date);

  /// No description provided for @calendarDeleteTaskConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\"?'**
  String calendarDeleteTaskConfirm(Object title);

  /// No description provided for @calendarErrorTitleEmptyFriendly.
  ///
  /// In en, this message translates to:
  /// **'Title cannot be empty'**
  String get calendarErrorTitleEmptyFriendly;

  /// No description provided for @calendarExportFormatIcsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Compatible with other apps (recurrence & checklists excluded)'**
  String get calendarExportFormatIcsSubtitle;

  /// No description provided for @calendarExportFormatIcsTitle.
  ///
  /// In en, this message translates to:
  /// **'Export .ics'**
  String get calendarExportFormatIcsTitle;

  /// No description provided for @calendarRemovePathConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this task from \"{name}\"?'**
  String calendarRemovePathConfirm(Object name);

  /// No description provided for @calendarSandboxHint.
  ///
  /// In en, this message translates to:
  /// **'Plan tasks here before assigning them to a path.'**
  String get calendarSandboxHint;

  /// No description provided for @chatAlertHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get chatAlertHide;

  /// No description provided for @chatAlertIgnore.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get chatAlertIgnore;

  /// No description provided for @chatAttachmentTapToLoad.
  ///
  /// In en, this message translates to:
  /// **'Tap to load'**
  String get chatAttachmentTapToLoad;

  /// No description provided for @chatMessageAddRecipientSuccess.
  ///
  /// In en, this message translates to:
  /// **'Added {recipient}'**
  String chatMessageAddRecipientSuccess(Object recipient);

  /// No description provided for @chatMessageAddRecipients.
  ///
  /// In en, this message translates to:
  /// **'Add recipients'**
  String get chatMessageAddRecipients;

  /// No description provided for @chatMessageCreateChat.
  ///
  /// In en, this message translates to:
  /// **'Create chat'**
  String get chatMessageCreateChat;

  /// No description provided for @chatMessageCreateChatFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not create chat: {reason}'**
  String chatMessageCreateChatFailure(Object reason);

  /// No description provided for @chatMessageInfoDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get chatMessageInfoDevice;

  /// No description provided for @chatMessageInfoError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get chatMessageInfoError;

  /// No description provided for @chatMessageInfoProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get chatMessageInfoProtocol;

  /// No description provided for @chatMessageInfoTimestamp.
  ///
  /// In en, this message translates to:
  /// **'Timestamp'**
  String get chatMessageInfoTimestamp;

  /// No description provided for @chatMessageOpenChat.
  ///
  /// In en, this message translates to:
  /// **'Open chat'**
  String get chatMessageOpenChat;

  /// No description provided for @chatMessageStatusDisplayed.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get chatMessageStatusDisplayed;

  /// No description provided for @chatMessageStatusReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get chatMessageStatusReceived;

  /// No description provided for @chatMessageStatusSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get chatMessageStatusSent;

  /// No description provided for @commonActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get commonActions;

  /// No description provided for @commonNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get commonNext;

  /// No description provided for @commonPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get commonPrevious;

  /// No description provided for @emailDemoAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Account: {account}'**
  String emailDemoAccountLabel(Object account);

  /// No description provided for @emailDemoDefaultMessage.
  ///
  /// In en, this message translates to:
  /// **'Hello from Axichat'**
  String get emailDemoDefaultMessage;

  /// No description provided for @emailDemoDisplayNameSelf.
  ///
  /// In en, this message translates to:
  /// **'Self'**
  String get emailDemoDisplayNameSelf;

  /// No description provided for @emailDemoErrorMissingPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Missing database passphrase.'**
  String get emailDemoErrorMissingPassphrase;

  /// No description provided for @emailDemoErrorMissingPrefix.
  ///
  /// In en, this message translates to:
  /// **'Missing database prefix.'**
  String get emailDemoErrorMissingPrefix;

  /// No description provided for @emailDemoErrorMissingProfile.
  ///
  /// In en, this message translates to:
  /// **'No primary profile found. Log in first.'**
  String get emailDemoErrorMissingProfile;

  /// No description provided for @emailDemoMessageLabel.
  ///
  /// In en, this message translates to:
  /// **'Demo message'**
  String get emailDemoMessageLabel;

  /// No description provided for @emailDemoProvisionButton.
  ///
  /// In en, this message translates to:
  /// **'Provision Email'**
  String get emailDemoProvisionButton;

  /// No description provided for @emailDemoSendButton.
  ///
  /// In en, this message translates to:
  /// **'Send Demo Message'**
  String get emailDemoSendButton;

  /// No description provided for @emailDemoStatusIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get emailDemoStatusIdle;

  /// No description provided for @emailDemoStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String emailDemoStatusLabel(Object status);

  /// No description provided for @emailDemoStatusLoginToProvision.
  ///
  /// In en, this message translates to:
  /// **'Log in to provision email.'**
  String get emailDemoStatusLoginToProvision;

  /// No description provided for @emailDemoStatusNotProvisioned.
  ///
  /// In en, this message translates to:
  /// **'Not provisioned'**
  String get emailDemoStatusNotProvisioned;

  /// No description provided for @emailDemoStatusProvisionFailed.
  ///
  /// In en, this message translates to:
  /// **'Provisioning failed: {error}'**
  String emailDemoStatusProvisionFailed(Object error);

  /// No description provided for @emailDemoStatusProvisionFirst.
  ///
  /// In en, this message translates to:
  /// **'Provision an account first.'**
  String get emailDemoStatusProvisionFirst;

  /// No description provided for @emailDemoStatusProvisioned.
  ///
  /// In en, this message translates to:
  /// **'Provisioned {address}'**
  String emailDemoStatusProvisioned(Object address);

  /// No description provided for @emailDemoStatusProvisioning.
  ///
  /// In en, this message translates to:
  /// **'Provisioning email account…'**
  String get emailDemoStatusProvisioning;

  /// No description provided for @emailDemoStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get emailDemoStatusReady;

  /// No description provided for @emailDemoStatusSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed: {error}'**
  String emailDemoStatusSendFailed(Object error);

  /// No description provided for @emailDemoStatusSending.
  ///
  /// In en, this message translates to:
  /// **'Sending demo message…'**
  String get emailDemoStatusSending;

  /// No description provided for @emailDemoStatusSent.
  ///
  /// In en, this message translates to:
  /// **'Sent demo message (id={id})'**
  String emailDemoStatusSent(Object id);

  /// No description provided for @emailDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'Email Transport Demo'**
  String get emailDemoTitle;

  /// No description provided for @verificationAddLabelPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Add label'**
  String get verificationAddLabelPlaceholder;

  /// No description provided for @verificationFingerprintChanged.
  ///
  /// In en, this message translates to:
  /// **'This device key changed. Check the new fingerprint before verifying it.'**
  String get verificationFingerprintChanged;

  /// No description provided for @verificationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update encryption. Please try again.'**
  String get verificationFailed;

  /// No description provided for @verificationCurrentDevice.
  ///
  /// In en, this message translates to:
  /// **'Current device'**
  String get verificationCurrentDevice;

  /// No description provided for @verificationDeviceIdLabel.
  ///
  /// In en, this message translates to:
  /// **'ID: {id}'**
  String verificationDeviceIdLabel(Object id);

  /// No description provided for @verificationNotTrusted.
  ///
  /// In en, this message translates to:
  /// **'Not trusted'**
  String get verificationNotTrusted;

  /// No description provided for @verificationRegenerateDevice.
  ///
  /// In en, this message translates to:
  /// **'Regenerate device'**
  String get verificationRegenerateDevice;

  /// No description provided for @verificationRegenerateWarning.
  ///
  /// In en, this message translates to:
  /// **'Only do this if you are an expert.'**
  String get verificationRegenerateWarning;

  /// No description provided for @verificationTrustBlind.
  ///
  /// In en, this message translates to:
  /// **'Blind trust'**
  String get verificationTrustBlind;

  /// No description provided for @verificationTrustNone.
  ///
  /// In en, this message translates to:
  /// **'No trust'**
  String get verificationTrustNone;

  /// No description provided for @verificationTrustVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get verificationTrustVerified;

  /// No description provided for @verificationTrusted.
  ///
  /// In en, this message translates to:
  /// **'Trusted'**
  String get verificationTrusted;

  /// No description provided for @avatarSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Avatar saved.'**
  String get avatarSavedMessage;

  /// No description provided for @avatarOpenError.
  ///
  /// In en, this message translates to:
  /// **'Unable to open that file.'**
  String get avatarOpenError;

  /// No description provided for @avatarReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read that file.'**
  String get avatarReadError;

  /// No description provided for @avatarInvalidImageError.
  ///
  /// In en, this message translates to:
  /// **'That file is not a valid image.'**
  String get avatarInvalidImageError;

  /// No description provided for @avatarProcessError.
  ///
  /// In en, this message translates to:
  /// **'Unable to process that image.'**
  String get avatarProcessError;

  /// No description provided for @avatarTemplateLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load that avatar option.'**
  String get avatarTemplateLoadError;

  /// No description provided for @avatarMissingDraftError.
  ///
  /// In en, this message translates to:
  /// **'Pick or build an avatar first.'**
  String get avatarMissingDraftError;

  /// No description provided for @avatarXmppDisconnectedError.
  ///
  /// In en, this message translates to:
  /// **'Connect to XMPP before saving your avatar.'**
  String get avatarXmppDisconnectedError;

  /// No description provided for @avatarPublishRejectedError.
  ///
  /// In en, this message translates to:
  /// **'Your server rejected avatar publishing.'**
  String get avatarPublishRejectedError;

  /// No description provided for @avatarPublishTimeoutError.
  ///
  /// In en, this message translates to:
  /// **'Avatar upload timed out. Please try again.'**
  String get avatarPublishTimeoutError;

  /// No description provided for @avatarPublishGenericError.
  ///
  /// In en, this message translates to:
  /// **'Could not publish avatar. Check your connection and try again.'**
  String get avatarPublishGenericError;

  /// No description provided for @avatarPublishUnexpectedError.
  ///
  /// In en, this message translates to:
  /// **'Unexpected error while uploading avatar.'**
  String get avatarPublishUnexpectedError;

  /// No description provided for @avatarCropTitle.
  ///
  /// In en, this message translates to:
  /// **'Crop & focus'**
  String get avatarCropTitle;

  /// No description provided for @avatarCropDescription.
  ///
  /// In en, this message translates to:
  /// **'Drag or resize the square to set your crop. Reset to center and follow the circle to match the saved avatar.'**
  String get avatarCropDescription;

  /// No description provided for @avatarCropPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Add a photo or pick a default avatar to adjust the framing.'**
  String get avatarCropPlaceholder;

  /// No description provided for @avatarCropSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'{pixels} px crop'**
  String avatarCropSizeLabel(Object pixels);

  /// No description provided for @avatarCropSavedSize.
  ///
  /// In en, this message translates to:
  /// **'Saved at 256×256 • < 64 KB'**
  String get avatarCropSavedSize;

  /// No description provided for @avatarBackgroundTitle.
  ///
  /// In en, this message translates to:
  /// **'Background color'**
  String get avatarBackgroundTitle;

  /// No description provided for @avatarBackgroundDescription.
  ///
  /// In en, this message translates to:
  /// **'Use the wheel or presets to tint transparent avatars before saving.'**
  String get avatarBackgroundDescription;

  /// No description provided for @avatarBackgroundWheelTitle.
  ///
  /// In en, this message translates to:
  /// **'Wheel & hex'**
  String get avatarBackgroundWheelTitle;

  /// No description provided for @avatarBackgroundWheelDescription.
  ///
  /// In en, this message translates to:
  /// **'Drag the wheel or enter a hex value.'**
  String get avatarBackgroundWheelDescription;

  /// No description provided for @avatarBackgroundTransparent.
  ///
  /// In en, this message translates to:
  /// **'Transparent'**
  String get avatarBackgroundTransparent;

  /// No description provided for @avatarBackgroundPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview saved circle tint.'**
  String get avatarBackgroundPreview;

  /// No description provided for @avatarDefaultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Default avatars'**
  String get avatarDefaultsTitle;

  /// No description provided for @avatarCategoryAbstract.
  ///
  /// In en, this message translates to:
  /// **'Abstract'**
  String get avatarCategoryAbstract;

  /// No description provided for @avatarCategoryStem.
  ///
  /// In en, this message translates to:
  /// **'STEM'**
  String get avatarCategoryStem;

  /// No description provided for @avatarCategorySports.
  ///
  /// In en, this message translates to:
  /// **'Sports'**
  String get avatarCategorySports;

  /// No description provided for @avatarCategoryMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get avatarCategoryMusic;

  /// No description provided for @avatarCategoryMisc.
  ///
  /// In en, this message translates to:
  /// **'Hobbies & Games'**
  String get avatarCategoryMisc;

  /// No description provided for @avatarTemplateAbstract.
  ///
  /// In en, this message translates to:
  /// **'Abstract {index}'**
  String avatarTemplateAbstract(Object index);

  /// No description provided for @avatarTemplateAtom.
  ///
  /// In en, this message translates to:
  /// **'Atom'**
  String get avatarTemplateAtom;

  /// No description provided for @avatarTemplateBeaker.
  ///
  /// In en, this message translates to:
  /// **'Beaker'**
  String get avatarTemplateBeaker;

  /// No description provided for @avatarTemplateCompass.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get avatarTemplateCompass;

  /// No description provided for @avatarTemplateCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get avatarTemplateCpu;

  /// No description provided for @avatarTemplateGear.
  ///
  /// In en, this message translates to:
  /// **'Gear'**
  String get avatarTemplateGear;

  /// No description provided for @avatarTemplateGlobe.
  ///
  /// In en, this message translates to:
  /// **'Globe'**
  String get avatarTemplateGlobe;

  /// No description provided for @avatarTemplateLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop'**
  String get avatarTemplateLaptop;

  /// No description provided for @avatarTemplateMicroscope.
  ///
  /// In en, this message translates to:
  /// **'Microscope'**
  String get avatarTemplateMicroscope;

  /// No description provided for @avatarTemplateRobot.
  ///
  /// In en, this message translates to:
  /// **'Robot'**
  String get avatarTemplateRobot;

  /// No description provided for @avatarTemplateStethoscope.
  ///
  /// In en, this message translates to:
  /// **'Stethoscope'**
  String get avatarTemplateStethoscope;

  /// No description provided for @avatarTemplateTelescope.
  ///
  /// In en, this message translates to:
  /// **'Telescope'**
  String get avatarTemplateTelescope;

  /// No description provided for @avatarTemplateArchery.
  ///
  /// In en, this message translates to:
  /// **'Archery'**
  String get avatarTemplateArchery;

  /// No description provided for @avatarTemplateBaseball.
  ///
  /// In en, this message translates to:
  /// **'Baseball'**
  String get avatarTemplateBaseball;

  /// No description provided for @avatarTemplateBasketball.
  ///
  /// In en, this message translates to:
  /// **'Basketball'**
  String get avatarTemplateBasketball;

  /// No description provided for @avatarTemplateBoxing.
  ///
  /// In en, this message translates to:
  /// **'Boxing'**
  String get avatarTemplateBoxing;

  /// No description provided for @avatarTemplateCycling.
  ///
  /// In en, this message translates to:
  /// **'Cycling'**
  String get avatarTemplateCycling;

  /// No description provided for @avatarTemplateDarts.
  ///
  /// In en, this message translates to:
  /// **'Darts'**
  String get avatarTemplateDarts;

  /// No description provided for @avatarTemplateFootball.
  ///
  /// In en, this message translates to:
  /// **'Football'**
  String get avatarTemplateFootball;

  /// No description provided for @avatarTemplateGolf.
  ///
  /// In en, this message translates to:
  /// **'Golf'**
  String get avatarTemplateGolf;

  /// No description provided for @avatarTemplatePingPong.
  ///
  /// In en, this message translates to:
  /// **'Ping Pong'**
  String get avatarTemplatePingPong;

  /// No description provided for @avatarTemplateSkiing.
  ///
  /// In en, this message translates to:
  /// **'Skiing'**
  String get avatarTemplateSkiing;

  /// No description provided for @avatarTemplateSoccer.
  ///
  /// In en, this message translates to:
  /// **'Soccer'**
  String get avatarTemplateSoccer;

  /// No description provided for @avatarTemplateTennis.
  ///
  /// In en, this message translates to:
  /// **'Tennis'**
  String get avatarTemplateTennis;

  /// No description provided for @avatarTemplateVolleyball.
  ///
  /// In en, this message translates to:
  /// **'Volleyball'**
  String get avatarTemplateVolleyball;

  /// No description provided for @avatarTemplateDrums.
  ///
  /// In en, this message translates to:
  /// **'Drums'**
  String get avatarTemplateDrums;

  /// No description provided for @avatarTemplateElectricGuitar.
  ///
  /// In en, this message translates to:
  /// **'Electric Guitar'**
  String get avatarTemplateElectricGuitar;

  /// No description provided for @avatarTemplateGuitar.
  ///
  /// In en, this message translates to:
  /// **'Guitar'**
  String get avatarTemplateGuitar;

  /// No description provided for @avatarTemplateMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get avatarTemplateMicrophone;

  /// No description provided for @avatarTemplatePiano.
  ///
  /// In en, this message translates to:
  /// **'Piano'**
  String get avatarTemplatePiano;

  /// No description provided for @avatarTemplateSaxophone.
  ///
  /// In en, this message translates to:
  /// **'Saxophone'**
  String get avatarTemplateSaxophone;

  /// No description provided for @avatarTemplateViolin.
  ///
  /// In en, this message translates to:
  /// **'Violin'**
  String get avatarTemplateViolin;

  /// No description provided for @avatarTemplateCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get avatarTemplateCards;

  /// No description provided for @avatarTemplateChess.
  ///
  /// In en, this message translates to:
  /// **'Chess'**
  String get avatarTemplateChess;

  /// No description provided for @avatarTemplateChessAlt.
  ///
  /// In en, this message translates to:
  /// **'Chess Alt'**
  String get avatarTemplateChessAlt;

  /// No description provided for @avatarTemplateDice.
  ///
  /// In en, this message translates to:
  /// **'Dice'**
  String get avatarTemplateDice;

  /// No description provided for @avatarTemplateDiceAlt.
  ///
  /// In en, this message translates to:
  /// **'Dice Alt'**
  String get avatarTemplateDiceAlt;

  /// No description provided for @avatarTemplateEsports.
  ///
  /// In en, this message translates to:
  /// **'Esports'**
  String get avatarTemplateEsports;

  /// No description provided for @avatarTemplateSword.
  ///
  /// In en, this message translates to:
  /// **'Sword'**
  String get avatarTemplateSword;

  /// No description provided for @avatarTemplateVideoGames.
  ///
  /// In en, this message translates to:
  /// **'Video Games'**
  String get avatarTemplateVideoGames;

  /// No description provided for @avatarTemplateVideoGamesAlt.
  ///
  /// In en, this message translates to:
  /// **'Video Games Alt'**
  String get avatarTemplateVideoGamesAlt;

  /// No description provided for @commonDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get commonDone;

  /// No description provided for @commonRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get commonRename;

  /// No description provided for @calendarHour.
  ///
  /// In en, this message translates to:
  /// **'Hour'**
  String get calendarHour;

  /// No description provided for @calendarMinute.
  ///
  /// In en, this message translates to:
  /// **'Minute'**
  String get calendarMinute;

  /// No description provided for @calendarPasteTaskHere.
  ///
  /// In en, this message translates to:
  /// **'Paste Task Here'**
  String get calendarPasteTaskHere;

  /// No description provided for @calendarQuickAddTask.
  ///
  /// In en, this message translates to:
  /// **'Quick Add Task'**
  String get calendarQuickAddTask;

  /// No description provided for @calendarSplitTaskAt.
  ///
  /// In en, this message translates to:
  /// **'Split task at'**
  String get calendarSplitTaskAt;

  /// No description provided for @calendarAddDayEvent.
  ///
  /// In en, this message translates to:
  /// **'Add day event'**
  String get calendarAddDayEvent;

  /// No description provided for @calendarZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out (Ctrl/Cmd + -)'**
  String get calendarZoomOut;

  /// No description provided for @calendarZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in (Ctrl/Cmd + +)'**
  String get calendarZoomIn;

  /// No description provided for @calendarChecklistItem.
  ///
  /// In en, this message translates to:
  /// **'Checklist item'**
  String get calendarChecklistItem;

  /// No description provided for @calendarRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove item'**
  String get calendarRemoveItem;

  /// No description provided for @calendarChecklistAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add an item'**
  String get calendarChecklistAddHint;

  /// No description provided for @calendarAddChecklistItem.
  ///
  /// In en, this message translates to:
  /// **'Add checklist item'**
  String get calendarAddChecklistItem;

  /// No description provided for @calendarRepeatTimes.
  ///
  /// In en, this message translates to:
  /// **'Repeat times'**
  String get calendarRepeatTimes;

  /// No description provided for @calendarDayEventHint.
  ///
  /// In en, this message translates to:
  /// **'Birthday, holiday, or note'**
  String get calendarDayEventHint;

  /// No description provided for @calendarOptionalDetails.
  ///
  /// In en, this message translates to:
  /// **'Optional details'**
  String get calendarOptionalDetails;

  /// No description provided for @calendarDates.
  ///
  /// In en, this message translates to:
  /// **'Dates'**
  String get calendarDates;

  /// No description provided for @calendarTaskEntryHint.
  ///
  /// In en, this message translates to:
  /// **'What needs doing?'**
  String get calendarTaskEntryHint;

  /// No description provided for @calendarDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get calendarDescriptionLabel;

  /// No description provided for @calendarLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get calendarLocationLabel;

  /// No description provided for @calendarSetDeadline.
  ///
  /// In en, this message translates to:
  /// **'Set deadline'**
  String get calendarSetDeadline;

  /// No description provided for @calendarTaskTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Task title'**
  String get calendarTaskTitleHint;

  /// No description provided for @calendarDescriptionOptionalHint.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get calendarDescriptionOptionalHint;

  /// No description provided for @calendarLocationOptionalHint.
  ///
  /// In en, this message translates to:
  /// **'Location (optional)'**
  String get calendarLocationOptionalHint;

  /// No description provided for @calendarCloseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get calendarCloseTooltip;

  /// No description provided for @calendarBranch.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get calendarBranch;

  /// No description provided for @calendarPickDifferentTask.
  ///
  /// In en, this message translates to:
  /// **'Pick a different task for this slot'**
  String get calendarPickDifferentTask;

  /// No description provided for @calendarSyncRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get calendarSyncRequest;

  /// No description provided for @calendarSyncPush.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get calendarSyncPush;

  /// No description provided for @calendarImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get calendarImportant;

  /// No description provided for @calendarUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get calendarUrgent;

  /// No description provided for @calendarClearSchedule.
  ///
  /// In en, this message translates to:
  /// **'Clear schedule'**
  String get calendarClearSchedule;

  /// No description provided for @calendarEditTaskTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit task'**
  String get calendarEditTaskTooltip;

  /// No description provided for @calendarDeleteTaskTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete task'**
  String get calendarDeleteTaskTooltip;

  /// No description provided for @calendarBackToChats.
  ///
  /// In en, this message translates to:
  /// **'Back to chats'**
  String get calendarBackToChats;

  /// No description provided for @calendarBackToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to login'**
  String get calendarBackToLogin;

  /// No description provided for @calendarRemindersSection.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get calendarRemindersSection;

  /// No description provided for @settingsAutoLoadEmailImages.
  ///
  /// In en, this message translates to:
  /// **'Auto-load email images'**
  String get settingsAutoLoadEmailImages;

  /// No description provided for @settingsAutoLoadEmailImagesDescription.
  ///
  /// In en, this message translates to:
  /// **'May reveal your IP address to senders'**
  String get settingsAutoLoadEmailImagesDescription;

  /// No description provided for @settingsAutoDownloadImages.
  ///
  /// In en, this message translates to:
  /// **'Auto-download images'**
  String get settingsAutoDownloadImages;

  /// No description provided for @settingsAutoDownloadImagesDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies when this chat allows automatic downloads.'**
  String get settingsAutoDownloadImagesDescription;

  /// No description provided for @settingsAutoDownloadVideos.
  ///
  /// In en, this message translates to:
  /// **'Auto-download videos'**
  String get settingsAutoDownloadVideos;

  /// No description provided for @settingsAutoDownloadVideosDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies when this chat allows automatic downloads.'**
  String get settingsAutoDownloadVideosDescription;

  /// No description provided for @settingsAutoDownloadDocuments.
  ///
  /// In en, this message translates to:
  /// **'Auto-download documents'**
  String get settingsAutoDownloadDocuments;

  /// No description provided for @settingsAutoDownloadDocumentsDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies when this chat allows automatic downloads.'**
  String get settingsAutoDownloadDocumentsDescription;

  /// No description provided for @settingsAutoDownloadArchives.
  ///
  /// In en, this message translates to:
  /// **'Auto-download archives'**
  String get settingsAutoDownloadArchives;

  /// No description provided for @settingsAutoDownloadArchivesDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies when this chat allows automatic downloads.'**
  String get settingsAutoDownloadArchivesDescription;

  /// No description provided for @settingsAutoDownloadScopeAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get settingsAutoDownloadScopeAlways;

  /// No description provided for @settingsAutoDownloadScopeTrustedContacts.
  ///
  /// In en, this message translates to:
  /// **'Only for trusted contacts.'**
  String get settingsAutoDownloadScopeTrustedContacts;

  /// No description provided for @emailEncryptionBetaLabel.
  ///
  /// In en, this message translates to:
  /// **'Email encryption'**
  String get emailEncryptionBetaLabel;

  /// No description provided for @emailEncryptionBetaChip.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get emailEncryptionBetaChip;

  /// No description provided for @emailEncryptionBetaEnabledStatus.
  ///
  /// In en, this message translates to:
  /// **'On for {address}'**
  String emailEncryptionBetaEnabledStatus(Object address);

  /// No description provided for @emailEncryptionBetaDisabledStatus.
  ///
  /// In en, this message translates to:
  /// **'Off for {address}'**
  String emailEncryptionBetaDisabledStatus(Object address);

  /// No description provided for @emailEncryptionBetaDisabledExistingKeyStatus.
  ///
  /// In en, this message translates to:
  /// **'Off for {address}; existing key on this device'**
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address);

  /// No description provided for @emailEncryptionBetaEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get emailEncryptionBetaEnableAction;

  /// No description provided for @emailEncryptionBetaDisableAction.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get emailEncryptionBetaDisableAction;

  /// No description provided for @emailEncryptionBetaWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Email encryption'**
  String get emailEncryptionBetaWarningTitle;

  /// No description provided for @emailEncryptionBetaWarningBody.
  ///
  /// In en, this message translates to:
  /// **'Only turn this on if you understand OpenPGP keys. This is a one-way key setup: if this device does not already have an email encryption key, the key you import or create next becomes the local self key for this email account. Treat this as your only chance to import your own private key for this account; after a self key exists, Axichat will use that key and will not offer replacement here. This beta can make email less convenient: encryption is opportunistic, not every outgoing email will be encrypted, and encrypted mail is harder to use across devices. Each device must manually import the same private key, or it may not be able to read encrypted messages. This setting only affects email sends. Regular chat/XMPP sends do not use this OpenPGP email encryption unless you send as email from the send button long-press menu or turn on email sending in that chat\'s settings. If you want the normal email experience, leave this off.'**
  String get emailEncryptionBetaWarningBody;

  /// No description provided for @emailEncryptionBetaExistingKeyWarningBody.
  ///
  /// In en, this message translates to:
  /// **'This device already has an OpenPGP email key for this account. Turning this on will use that existing key; Axichat will not offer import or replacement here. You can turn beta off later for future sends, but that will not delete or change the key. This setting only affects email sends. Regular chat/XMPP sends do not use this OpenPGP email encryption unless you send as email from the send button long-press menu or turn on email sending in that chat\'s settings.'**
  String get emailEncryptionBetaExistingKeyWarningBody;

  /// No description provided for @emailEncryptionBetaChooseActionTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose key setup'**
  String get emailEncryptionBetaChooseActionTitle;

  /// No description provided for @emailEncryptionBetaChooseActionBody.
  ///
  /// In en, this message translates to:
  /// **'This is your only chance to import your own private key for this account. Import an unencrypted ASCII-armored OpenPGP private key now, or create a new key and save the exported archive.'**
  String get emailEncryptionBetaChooseActionBody;

  /// No description provided for @emailEncryptionBetaImportAction.
  ///
  /// In en, this message translates to:
  /// **'Import key'**
  String get emailEncryptionBetaImportAction;

  /// No description provided for @emailEncryptionBetaCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create key'**
  String get emailEncryptionBetaCreateAction;

  /// No description provided for @emailEncryptionBetaExportFilename.
  ///
  /// In en, this message translates to:
  /// **'axichat-email-openpgp-key.zip'**
  String get emailEncryptionBetaExportFilename;

  /// No description provided for @emailEncryptionBetaUnsupportedFormat.
  ///
  /// In en, this message translates to:
  /// **'Use an unencrypted ASCII-armored OpenPGP private key. Passphrase-protected and binary .gpg keys are unsupported in this beta.'**
  String get emailEncryptionBetaUnsupportedFormat;

  /// No description provided for @emailEncryptionBetaAmbiguousArchive.
  ///
  /// In en, this message translates to:
  /// **'That archive has multiple possible private keys. Export archives need exactly one default private key.'**
  String get emailEncryptionBetaAmbiguousArchive;

  /// No description provided for @emailEncryptionBetaNoPrivateKeyFound.
  ///
  /// In en, this message translates to:
  /// **'No ASCII-armored OpenPGP private key was found.'**
  String get emailEncryptionBetaNoPrivateKeyFound;

  /// No description provided for @emailEncryptionBetaImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Key import failed. Passphrase-protected keys are unsupported in this beta.'**
  String get emailEncryptionBetaImportFailed;

  /// No description provided for @emailEncryptionBetaExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Key export failed.'**
  String get emailEncryptionBetaExportFailed;

  /// No description provided for @emailEncryptionBetaSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The key archive was not saved.'**
  String get emailEncryptionBetaSaveFailed;

  /// No description provided for @emailEncryptionBetaNoActiveAccount.
  ///
  /// In en, this message translates to:
  /// **'Set up email before enabling email encryption beta.'**
  String get emailEncryptionBetaNoActiveAccount;

  /// No description provided for @emailEncryptionBetaActivationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Email encryption beta is on for this device.'**
  String get emailEncryptionBetaActivationSuccess;

  /// No description provided for @emailEncryptionBetaDisableSuccess.
  ///
  /// In en, this message translates to:
  /// **'Email encryption beta is off for future new sends.'**
  String get emailEncryptionBetaDisableSuccess;

  /// No description provided for @emailEncryptionKeyIdentityWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm key identity'**
  String get emailEncryptionKeyIdentityWarningTitle;

  /// No description provided for @emailEncryptionKeyIdentityWarningBody.
  ///
  /// In en, this message translates to:
  /// **'This private key does not list the active email address. Fingerprint: {fingerprint}. Identities: {identities}. Continue only if you verified this key belongs to the active account.'**
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  );

  /// No description provided for @emailEncryptionKeyIdentityNoIdentities.
  ///
  /// In en, this message translates to:
  /// **'No identities in key'**
  String get emailEncryptionKeyIdentityNoIdentities;

  /// No description provided for @contactEmailEncryptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Email encryption key'**
  String get contactEmailEncryptionTitle;

  /// No description provided for @contactEmailEncryptionActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get contactEmailEncryptionActive;

  /// No description provided for @contactEmailEncryptionInactiveBetaOff.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get contactEmailEncryptionInactiveBetaOff;

  /// No description provided for @contactEmailEncryptionNoKey.
  ///
  /// In en, this message translates to:
  /// **'Add a contact public key to encrypt future new email when your email encryption beta is on.'**
  String get contactEmailEncryptionNoKey;

  /// No description provided for @contactEmailEncryptionNoActiveAccount.
  ///
  /// In en, this message translates to:
  /// **'Set up email before adding contact public keys.'**
  String get contactEmailEncryptionNoActiveAccount;

  /// No description provided for @contactEmailEncryptionAddPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Add public key'**
  String get contactEmailEncryptionAddPublicKey;

  /// No description provided for @contactEmailEncryptionReplacePublicKey.
  ///
  /// In en, this message translates to:
  /// **'Replace public key'**
  String get contactEmailEncryptionReplacePublicKey;

  /// No description provided for @contactEmailEncryptionRemovePublicKey.
  ///
  /// In en, this message translates to:
  /// **'Remove key'**
  String get contactEmailEncryptionRemovePublicKey;

  /// No description provided for @contactEmailEncryptionRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove the saved public key for {address}? Future new email will use normal Autocrypt behavior.'**
  String contactEmailEncryptionRemoveConfirm(Object address);

  /// No description provided for @contactEmailEncryptionFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint: {fingerprint}'**
  String contactEmailEncryptionFingerprint(Object fingerprint);

  /// No description provided for @contactEmailEncryptionIdentityWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm contact key'**
  String get contactEmailEncryptionIdentityWarningTitle;

  /// No description provided for @contactEmailEncryptionIdentityWarningBody.
  ///
  /// In en, this message translates to:
  /// **'This public key does not list {address}. Fingerprint: {fingerprint}. Identities: {identities}. Continue only if you verified this key belongs to this contact.'**
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  );

  /// No description provided for @contactEmailEncryptionImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Contact public key saved.'**
  String get contactEmailEncryptionImportSuccess;

  /// No description provided for @contactEmailEncryptionRemoveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Contact public key removed.'**
  String get contactEmailEncryptionRemoveSuccess;

  /// No description provided for @contactEmailEncryptionUnsupportedFormat.
  ///
  /// In en, this message translates to:
  /// **'Use one unencrypted ASCII-armored OpenPGP public key file.'**
  String get contactEmailEncryptionUnsupportedFormat;

  /// No description provided for @contactEmailEncryptionImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Contact public key import failed.'**
  String get contactEmailEncryptionImportFailed;

  /// No description provided for @contactEmailEncryptionRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Contact public key removal failed.'**
  String get contactEmailEncryptionRemoveFailed;

  /// No description provided for @emailContactsImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import contacts'**
  String get emailContactsImportTitle;

  /// No description provided for @historyCorrectAccountAddress.
  ///
  /// In en, this message translates to:
  /// **'Correct the address and sign in again. Existing conversations stay with their original account.'**
  String get historyCorrectAccountAddress;

  /// No description provided for @historyEmailWindow.
  ///
  /// In en, this message translates to:
  /// **'Inbox is checked in batches. Sent is checked for the same period.'**
  String get historyEmailWindow;

  /// No description provided for @historyImportPaused.
  ///
  /// In en, this message translates to:
  /// **'Import paused.'**
  String get historyImportPaused;

  /// No description provided for @historyChooseSentFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose the folder where this account saves sent copies. Axichat checks one folder for sent mail. You can change it later.'**
  String get historyChooseSentFolder;

  /// No description provided for @historyIndexingSent.
  ///
  /// In en, this message translates to:
  /// **'Checking dates in Sent'**
  String get historyIndexingSent;

  /// No description provided for @historyImportingSent.
  ///
  /// In en, this message translates to:
  /// **'Importing sent mail'**
  String get historyImportingSent;

  /// No description provided for @historyWindowComplete.
  ///
  /// In en, this message translates to:
  /// **'Finished this history window'**
  String get historyWindowComplete;

  /// No description provided for @historyInboxCount.
  ///
  /// In en, this message translates to:
  /// **'Inbox checked {n} of up to {limit}'**
  String historyInboxCount(int n, int limit);

  /// No description provided for @historySentCount.
  ///
  /// In en, this message translates to:
  /// **'Sent checked {n} of {total}'**
  String historySentCount(int n, int total);

  /// No description provided for @historySentSince.
  ///
  /// In en, this message translates to:
  /// **'Sent since {date}'**
  String historySentSince(String date);

  /// No description provided for @historyAddedCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 message imported} other{{n} messages imported}}'**
  String historyAddedCount(int n);

  /// No description provided for @historyUnplacedCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 email skipped} other{{n} emails skipped}}'**
  String historyUnplacedCount(int n);

  /// No description provided for @historyImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import message history'**
  String get historyImportTitle;

  /// No description provided for @historyImportDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose an account and how many older entries to check, starting with the most recent available.'**
  String get historyImportDescription;

  /// No description provided for @historyImportLimit.
  ///
  /// In en, this message translates to:
  /// **'Messages per import'**
  String get historyImportLimit;

  /// No description provided for @historyImportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account unavailable'**
  String get historyImportUnavailable;

  /// No description provided for @historyImportQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting to start'**
  String get historyImportQueued;

  /// No description provided for @historyImportChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the server'**
  String get historyImportChecking;

  /// No description provided for @historyImportSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving messages on this device'**
  String get historyImportSaving;

  /// No description provided for @historyImportMore.
  ///
  /// In en, this message translates to:
  /// **'More history is available'**
  String get historyImportMore;

  /// No description provided for @historyImportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No older entries found'**
  String get historyImportEmpty;

  /// No description provided for @historyImportExhausted.
  ///
  /// In en, this message translates to:
  /// **'Reached the beginning of the archive'**
  String get historyImportExhausted;

  /// No description provided for @historyImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import interrupted. You can retry from the last saved page.'**
  String get historyImportFailed;

  /// No description provided for @historyImportCounts.
  ///
  /// In en, this message translates to:
  /// **'Checked {checked} of up to {limit} · Added {added}'**
  String historyImportCounts(int checked, int limit, int added);

  /// No description provided for @emailHistoryImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import email history'**
  String get emailHistoryImportTitle;

  /// No description provided for @emailHistoryImportBannerBody.
  ///
  /// In en, this message translates to:
  /// **'If this mailbox already has email, import it onto this device. Keep the app open until the import finishes. Large mailboxes can take a while.'**
  String get emailHistoryImportBannerBody;

  /// No description provided for @emailHistoryImportBannerAction.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get emailHistoryImportBannerAction;

  /// No description provided for @emailHistoryImportBannerRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get emailHistoryImportBannerRetry;

  /// No description provided for @emailHistoryImportBannerDismiss.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get emailHistoryImportBannerDismiss;

  /// No description provided for @emailHistoryImportCompletedTitle.
  ///
  /// In en, this message translates to:
  /// **'Email history check finished'**
  String get emailHistoryImportCompletedTitle;

  /// No description provided for @emailHistoryImportCompletedBody.
  ///
  /// In en, this message translates to:
  /// **'Axichat finished checking for older mail and added what was available. If email still seems missing, run it again from {location}.'**
  String emailHistoryImportCompletedBody(String location);

  /// No description provided for @emailHistoryImportFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Email import did not finish'**
  String get emailHistoryImportFailedTitle;

  /// No description provided for @emailHistoryImportFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Import could not finish. Check your connection, keep the app open, and try again.'**
  String get emailHistoryImportFailedBody;

  /// No description provided for @emailHistoryImportStartedMessage.
  ///
  /// In en, this message translates to:
  /// **'Email history import started.'**
  String get emailHistoryImportStartedMessage;

  /// No description provided for @emailHistoryImportFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Could not start email history import.'**
  String get emailHistoryImportFailedMessage;

  /// No description provided for @emailContactsImportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Gmail, Outlook, Yahoo CSVs, or vCards.'**
  String get emailContactsImportSubtitle;

  /// No description provided for @emailContactsImportFileAccessError.
  ///
  /// In en, this message translates to:
  /// **'Unable to access the selected file.'**
  String get emailContactsImportFileAccessError;

  /// No description provided for @emailContactsImportAction.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get emailContactsImportAction;

  /// No description provided for @emailContactsImportFormatLabel.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get emailContactsImportFormatLabel;

  /// No description provided for @emailContactsImportFileLabel.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get emailContactsImportFileLabel;

  /// No description provided for @emailContactsImportNoFile.
  ///
  /// In en, this message translates to:
  /// **'No file selected'**
  String get emailContactsImportNoFile;

  /// No description provided for @emailContactsImportChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get emailContactsImportChooseFile;

  /// No description provided for @emailContactsImportFormatGmail.
  ///
  /// In en, this message translates to:
  /// **'Gmail CSV'**
  String get emailContactsImportFormatGmail;

  /// No description provided for @emailContactsImportFormatOutlook.
  ///
  /// In en, this message translates to:
  /// **'Outlook CSV'**
  String get emailContactsImportFormatOutlook;

  /// No description provided for @emailContactsImportFormatYahoo.
  ///
  /// In en, this message translates to:
  /// **'Yahoo CSV'**
  String get emailContactsImportFormatYahoo;

  /// No description provided for @emailContactsImportFormatGenericCsv.
  ///
  /// In en, this message translates to:
  /// **'Generic CSV'**
  String get emailContactsImportFormatGenericCsv;

  /// No description provided for @emailContactsImportFormatVcard.
  ///
  /// In en, this message translates to:
  /// **'vCard (VCF)'**
  String get emailContactsImportFormatVcard;

  /// No description provided for @emailContactsImportNoValidContacts.
  ///
  /// In en, this message translates to:
  /// **'No valid contacts found.'**
  String get emailContactsImportNoValidContacts;

  /// No description provided for @emailContactsImportAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Set up email before importing contacts.'**
  String get emailContactsImportAccountRequired;

  /// No description provided for @emailContactsImportEmptyFile.
  ///
  /// In en, this message translates to:
  /// **'The selected file is empty.'**
  String get emailContactsImportEmptyFile;

  /// No description provided for @emailContactsImportReadFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that file.'**
  String get emailContactsImportReadFailure;

  /// No description provided for @emailContactsImportFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is too large to import.'**
  String get emailContactsImportFileTooLarge;

  /// No description provided for @emailContactsImportUnsupportedFile.
  ///
  /// In en, this message translates to:
  /// **'Unsupported file type.'**
  String get emailContactsImportUnsupportedFile;

  /// No description provided for @emailContactsImportNoContacts.
  ///
  /// In en, this message translates to:
  /// **'No contacts found in that file.'**
  String get emailContactsImportNoContacts;

  /// No description provided for @emailContactsImportTooManyContacts.
  ///
  /// In en, this message translates to:
  /// **'This file contains too many contacts to import.'**
  String get emailContactsImportTooManyContacts;

  /// No description provided for @emailContactsImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed.'**
  String get emailContactsImportFailed;

  /// No description provided for @emailContactsImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported {imported} contacts. {duplicates} duplicates, {invalid} invalid, {failed} failed.'**
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  );

  /// No description provided for @fanOutErrorNoRecipients.
  ///
  /// In en, this message translates to:
  /// **'Select at least one recipient.'**
  String get fanOutErrorNoRecipients;

  /// No description provided for @fanOutErrorResolveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t resolve recipients.'**
  String get fanOutErrorResolveFailed;

  /// No description provided for @fanOutErrorTooManyRecipients.
  ///
  /// In en, this message translates to:
  /// **'Too many recipients (max {max}).'**
  String fanOutErrorTooManyRecipients(int max);

  /// No description provided for @fanOutErrorEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a message or attachment before sending.'**
  String get fanOutErrorEmptyMessage;

  /// No description provided for @emailForwardingGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'Forward existing email'**
  String get emailForwardingGuideTitle;

  /// No description provided for @emailForwardingGuideSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Forward mail from Gmail, Outlook, or any provider.'**
  String get emailForwardingGuideSubtitle;

  /// No description provided for @emailForwardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Axichat'**
  String get emailForwardingWelcomeTitle;

  /// No description provided for @emailForwardingGuideIntro.
  ///
  /// In en, this message translates to:
  /// **'Receive forwarded messages at your Axichat address. Forwarding does not synchronize the original mailbox or send as that address.'**
  String get emailForwardingGuideIntro;

  /// No description provided for @emailForwardingGuideLinkExistingEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up email forwarding'**
  String get emailForwardingGuideLinkExistingEmailTitle;

  /// No description provided for @emailForwardingGuideAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Enter this address in your provider\'s forwarding settings.'**
  String get emailForwardingGuideAddressHint;

  /// No description provided for @emailForwardingGuideAddressFallback.
  ///
  /// In en, this message translates to:
  /// **'Your Axichat address will appear here.'**
  String get emailForwardingGuideAddressFallback;

  /// No description provided for @emailForwardingGuideLinksTitle.
  ///
  /// In en, this message translates to:
  /// **'This must be done in your existing email client. Your provider should have instructions. If you use Gmail or Outlook, here are their guides:'**
  String get emailForwardingGuideLinksTitle;

  /// No description provided for @emailForwardingGuideLinksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search your provider\'s help docs, or start here:'**
  String get emailForwardingGuideLinksSubtitle;

  /// No description provided for @emailForwardingWelcomeSetupFrom.
  ///
  /// In en, this message translates to:
  /// **'Setup forwarding from:'**
  String get emailForwardingWelcomeSetupFrom;

  /// No description provided for @emailForwardingWelcomeOtherProviderHint.
  ///
  /// In en, this message translates to:
  /// **'If you use another provider, their website should have instructions as well.'**
  String get emailForwardingWelcomeOtherProviderHint;

  /// No description provided for @emailForwardingGuideNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Message notifications'**
  String get emailForwardingGuideNotificationsTitle;

  /// No description provided for @emailForwardingGuideSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'You can do this later in settings.'**
  String get emailForwardingGuideSettingsHint;

  /// No description provided for @emailForwardingGuideSkipLabel.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get emailForwardingGuideSkipLabel;

  /// No description provided for @emailForwardingProviderGmail.
  ///
  /// In en, this message translates to:
  /// **'Gmail'**
  String get emailForwardingProviderGmail;

  /// No description provided for @emailForwardingProviderOutlook.
  ///
  /// In en, this message translates to:
  /// **'Outlook'**
  String get emailForwardingProviderOutlook;

  /// No description provided for @chatChooseTextToAdd.
  ///
  /// In en, this message translates to:
  /// **'Choose text to add'**
  String get chatChooseTextToAdd;

  /// No description provided for @notificationChannelMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get notificationChannelMessages;

  /// No description provided for @notificationNewMessageTitle.
  ///
  /// In en, this message translates to:
  /// **'New message'**
  String get notificationNewMessageTitle;

  /// No description provided for @notificationNewEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'New email'**
  String get notificationNewEmailTitle;

  /// No description provided for @notificationOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Open notification'**
  String get notificationOpenAction;

  /// No description provided for @notificationAttachmentLabel.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get notificationAttachmentLabel;

  /// No description provided for @notificationAttachmentLabelWithName.
  ///
  /// In en, this message translates to:
  /// **'Attachment: {filename}'**
  String notificationAttachmentLabelWithName(String filename);

  /// No description provided for @notificationReactionFallback.
  ///
  /// In en, this message translates to:
  /// **'New reaction'**
  String get notificationReactionFallback;

  /// No description provided for @notificationReactionLabel.
  ///
  /// In en, this message translates to:
  /// **'Reaction: {reaction}'**
  String notificationReactionLabel(String reaction);

  /// No description provided for @notificationWebxdcFallback.
  ///
  /// In en, this message translates to:
  /// **'New update'**
  String get notificationWebxdcFallback;

  /// No description provided for @notificationBackgroundConnectionDisabledTitle.
  ///
  /// In en, this message translates to:
  /// **'Background connection disabled'**
  String get notificationBackgroundConnectionDisabledTitle;

  /// No description provided for @notificationBackgroundConnectionDisabledBody.
  ///
  /// In en, this message translates to:
  /// **'Android blocked Axichat\'s message service. Re-enable overlay and battery optimization permissions to restore background messaging.'**
  String get notificationBackgroundConnectionDisabledBody;

  /// No description provided for @calendarReminderDeadlineNow.
  ///
  /// In en, this message translates to:
  /// **'Deadline now'**
  String get calendarReminderDeadlineNow;

  /// No description provided for @calendarReminderDueIn.
  ///
  /// In en, this message translates to:
  /// **'Due in {duration}'**
  String calendarReminderDueIn(Object duration);

  /// No description provided for @calendarReminderStartingNow.
  ///
  /// In en, this message translates to:
  /// **'Starting now'**
  String get calendarReminderStartingNow;

  /// No description provided for @calendarReminderStartsIn.
  ///
  /// In en, this message translates to:
  /// **'Starts in {duration}'**
  String calendarReminderStartsIn(Object duration);

  /// No description provided for @calendarReminderHappeningToday.
  ///
  /// In en, this message translates to:
  /// **'Happening today'**
  String get calendarReminderHappeningToday;

  /// No description provided for @calendarReminderIn.
  ///
  /// In en, this message translates to:
  /// **'In {duration}'**
  String calendarReminderIn(Object duration);

  /// No description provided for @calendarReminderDurationDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} day} other {{count} days}}'**
  String calendarReminderDurationDays(num count);

  /// No description provided for @calendarReminderDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} hour} other {{count} hours}}'**
  String calendarReminderDurationHours(num count);

  /// No description provided for @calendarReminderDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} minute} other {{count} minutes}}'**
  String calendarReminderDurationMinutes(num count);

  /// No description provided for @calendarExportCalendar.
  ///
  /// In en, this message translates to:
  /// **'Export calendar'**
  String get calendarExportCalendar;

  /// No description provided for @calendarBackupCalendar.
  ///
  /// In en, this message translates to:
  /// **'Back up calendar'**
  String get calendarBackupCalendar;

  /// No description provided for @calendarImportCalendar.
  ///
  /// In en, this message translates to:
  /// **'Import calendar'**
  String get calendarImportCalendar;

  /// No description provided for @calendarSyncStatusSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get calendarSyncStatusSyncing;

  /// No description provided for @calendarSyncStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get calendarSyncStatusFailed;

  /// No description provided for @calendarSyncStatusSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get calendarSyncStatusSynced;

  /// No description provided for @calendarSyncStatusIdle.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get calendarSyncStatusIdle;

  /// No description provided for @calendarSplitTaskAtTime.
  ///
  /// In en, this message translates to:
  /// **'Split task at {time}'**
  String calendarSplitTaskAtTime(Object time);

  /// No description provided for @calendarSplitSelectTime.
  ///
  /// In en, this message translates to:
  /// **'Select split time'**
  String get calendarSplitSelectTime;

  /// No description provided for @calendarTaskMarkIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Mark incomplete'**
  String get calendarTaskMarkIncomplete;

  /// No description provided for @calendarTaskCompleteAction.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get calendarTaskCompleteAction;

  /// No description provided for @calendarTaskMarkComplete.
  ///
  /// In en, this message translates to:
  /// **'Mark complete'**
  String get calendarTaskMarkComplete;

  /// No description provided for @calendarTaskRemoveImportant.
  ///
  /// In en, this message translates to:
  /// **'Remove important flag'**
  String get calendarTaskRemoveImportant;

  /// No description provided for @calendarTaskMarkImportant.
  ///
  /// In en, this message translates to:
  /// **'Mark as important'**
  String get calendarTaskMarkImportant;

  /// No description provided for @calendarTaskRemoveUrgent.
  ///
  /// In en, this message translates to:
  /// **'Remove urgent flag'**
  String get calendarTaskRemoveUrgent;

  /// No description provided for @calendarTaskMarkUrgent.
  ///
  /// In en, this message translates to:
  /// **'Mark as urgent'**
  String get calendarTaskMarkUrgent;

  /// No description provided for @calendarDeselectTask.
  ///
  /// In en, this message translates to:
  /// **'Deselect task'**
  String get calendarDeselectTask;

  /// No description provided for @calendarAddTaskToSelection.
  ///
  /// In en, this message translates to:
  /// **'Add task to selection'**
  String get calendarAddTaskToSelection;

  /// No description provided for @calendarSelectTask.
  ///
  /// In en, this message translates to:
  /// **'Select task'**
  String get calendarSelectTask;

  /// No description provided for @calendarDeselectAllRepeats.
  ///
  /// In en, this message translates to:
  /// **'Deselect all repeats'**
  String get calendarDeselectAllRepeats;

  /// No description provided for @calendarAddAllRepeats.
  ///
  /// In en, this message translates to:
  /// **'Add all repeats'**
  String get calendarAddAllRepeats;

  /// No description provided for @calendarSelectAllRepeats.
  ///
  /// In en, this message translates to:
  /// **'Select all repeats'**
  String get calendarSelectAllRepeats;

  /// No description provided for @calendarAddToSelection.
  ///
  /// In en, this message translates to:
  /// **'Add to selection'**
  String get calendarAddToSelection;

  /// No description provided for @calendarSelectAllTasks.
  ///
  /// In en, this message translates to:
  /// **'Select all tasks'**
  String get calendarSelectAllTasks;

  /// No description provided for @calendarExitSelectionMode.
  ///
  /// In en, this message translates to:
  /// **'Exit selection mode'**
  String get calendarExitSelectionMode;

  /// No description provided for @calendarSplitTask.
  ///
  /// In en, this message translates to:
  /// **'Split task'**
  String get calendarSplitTask;

  /// No description provided for @calendarCopyTemplate.
  ///
  /// In en, this message translates to:
  /// **'Copy template'**
  String get calendarCopyTemplate;

  /// No description provided for @calendarTaskAddedMessage.
  ///
  /// In en, this message translates to:
  /// **'Task \"{title}\" added'**
  String calendarTaskAddedMessage(Object title);

  /// No description provided for @calendarTasksAddedMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {# task added} other {# tasks added}}'**
  String calendarTasksAddedMessage(num count);

  /// No description provided for @calendarTaskRemovedMessage.
  ///
  /// In en, this message translates to:
  /// **'Task \"{title}\" removed'**
  String calendarTaskRemovedMessage(Object title);

  /// No description provided for @calendarTasksRemovedMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {# task removed} other {# tasks removed}}'**
  String calendarTasksRemovedMessage(num count);

  /// No description provided for @calendarTaskRemovedTitle.
  ///
  /// In en, this message translates to:
  /// **'Task removed'**
  String get calendarTaskRemovedTitle;

  /// No description provided for @calendarDeadlinePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Set deadline (optional)'**
  String get calendarDeadlinePlaceholder;

  /// No description provided for @calendarTaskDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get calendarTaskDescriptionHint;

  /// No description provided for @calendarTaskLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Location (optional)'**
  String get calendarTaskLocationHint;

  /// No description provided for @calendarPickDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Pick date'**
  String get calendarPickDateLabel;

  /// No description provided for @calendarPickTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Pick time'**
  String get calendarPickTimeLabel;

  /// No description provided for @calendarReminderLabel.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get calendarReminderLabel;

  /// No description provided for @calendarEditDayEventTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit day event'**
  String get calendarEditDayEventTitle;

  /// No description provided for @calendarNewDayEventTitle.
  ///
  /// In en, this message translates to:
  /// **'New day event'**
  String get calendarNewDayEventTitle;

  /// No description provided for @commonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get commonAdd;

  /// No description provided for @commonTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get commonTitle;

  /// No description provided for @calendarShareUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Calendar sharing is unavailable.'**
  String get calendarShareUnavailable;

  /// No description provided for @calendarShareAvailability.
  ///
  /// In en, this message translates to:
  /// **'Share availability'**
  String get calendarShareAvailability;

  /// No description provided for @calendarShortcutUndo.
  ///
  /// In en, this message translates to:
  /// **'Ctrl/Cmd+Z'**
  String get calendarShortcutUndo;

  /// No description provided for @calendarShortcutRedo.
  ///
  /// In en, this message translates to:
  /// **'Ctrl/Cmd+Shift+Z'**
  String get calendarShortcutRedo;

  /// No description provided for @commonShortcutTooltip.
  ///
  /// In en, this message translates to:
  /// **'{tooltip} ({shortcut})'**
  String commonShortcutTooltip(Object tooltip, Object shortcut);

  /// No description provided for @calendarDragCanceled.
  ///
  /// In en, this message translates to:
  /// **'Drag canceled'**
  String get calendarDragCanceled;

  /// No description provided for @calendarDensity.
  ///
  /// In en, this message translates to:
  /// **'Calendar density'**
  String get calendarDensity;

  /// No description provided for @calendarZoomLabelCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get calendarZoomLabelCompact;

  /// No description provided for @calendarZoomLabelComfort.
  ///
  /// In en, this message translates to:
  /// **'Comfort'**
  String get calendarZoomLabelComfort;

  /// No description provided for @calendarZoomLabelExpanded.
  ///
  /// In en, this message translates to:
  /// **'Expanded'**
  String get calendarZoomLabelExpanded;

  /// No description provided for @calendarZoomLabelMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String calendarZoomLabelMinutes(Object minutes);

  /// No description provided for @calendarGuestModeNotice.
  ///
  /// In en, this message translates to:
  /// **'Guest mode saves on this device only'**
  String get calendarGuestModeNotice;

  /// No description provided for @calendarGuestTryAction.
  ///
  /// In en, this message translates to:
  /// **'Try guest calendar'**
  String get calendarGuestTryAction;

  /// No description provided for @calendarGuestSignUpToSync.
  ///
  /// In en, this message translates to:
  /// **'Sign Up to Sync'**
  String get calendarGuestSignUpToSync;

  /// No description provided for @calendarGuestExportNoData.
  ///
  /// In en, this message translates to:
  /// **'No calendar data available to export.'**
  String get calendarGuestExportNoData;

  /// No description provided for @calendarGuestExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export guest calendar'**
  String get calendarGuestExportTitle;

  /// No description provided for @calendarGuestExportShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat guest calendar export'**
  String get calendarGuestExportShareSubject;

  /// No description provided for @calendarGuestExportShareText.
  ///
  /// In en, this message translates to:
  /// **'Axichat guest calendar export ({format})'**
  String calendarGuestExportShareText(Object format);

  /// No description provided for @calendarGuestExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export calendar: {error}'**
  String calendarGuestExportFailed(Object error);

  /// No description provided for @calendarGuestImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import calendar'**
  String get calendarGuestImportTitle;

  /// No description provided for @calendarGuestImportWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Importing will merge data and override matching items in your current calendar. Continue?'**
  String get calendarGuestImportWarningMessage;

  /// No description provided for @calendarGuestImportConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get calendarGuestImportConfirmLabel;

  /// No description provided for @calendarGuestImportFileAccessError.
  ///
  /// In en, this message translates to:
  /// **'Unable to access the selected file.'**
  String get calendarGuestImportFileAccessError;

  /// No description provided for @calendarGuestImportNoData.
  ///
  /// In en, this message translates to:
  /// **'No calendar data detected in the selected file.'**
  String get calendarGuestImportNoData;

  /// No description provided for @calendarGuestImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed to apply changes.'**
  String get calendarGuestImportFailed;

  /// No description provided for @calendarGuestImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported calendar data.'**
  String get calendarGuestImportSuccess;

  /// No description provided for @calendarGuestImportNoTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks detected in the selected file.'**
  String get calendarGuestImportNoTasks;

  /// No description provided for @calendarGuestImportTasksSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported {count, plural, one {# task} other {# tasks}}.'**
  String calendarGuestImportTasksSuccess(num count);

  /// No description provided for @calendarGuestImportError.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String calendarGuestImportError(Object error);

  /// No description provided for @blocklistEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nobody blocked'**
  String get blocklistEmpty;

  /// No description provided for @chatMessageSubjectLabel.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get chatMessageSubjectLabel;

  /// No description provided for @chatMessageRecipientsLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipients'**
  String get chatMessageRecipientsLabel;

  /// No description provided for @chatMessageAlsoSentToLabel.
  ///
  /// In en, this message translates to:
  /// **'Also sent to'**
  String get chatMessageAlsoSentToLabel;

  /// No description provided for @chatMessageFromLabel.
  ///
  /// In en, this message translates to:
  /// **'From {sender}'**
  String chatMessageFromLabel(Object sender);

  /// No description provided for @chatMessageReactionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Reactions'**
  String get chatMessageReactionsLabel;

  /// No description provided for @commonClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get commonClearSelection;

  /// No description provided for @commonSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} selected} other {{count} selected}}'**
  String commonSelectedCount(num count);

  /// No description provided for @profileDeviceFingerprint.
  ///
  /// In en, this message translates to:
  /// **'OMEMO device fingerprint'**
  String get profileDeviceFingerprint;

  /// No description provided for @profileFingerprintUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint unavailable'**
  String get profileFingerprintUnavailable;

  /// No description provided for @axiVersionCurrentFeatures.
  ///
  /// In en, this message translates to:
  /// **'Current features:'**
  String get axiVersionCurrentFeatures;

  /// No description provided for @axiVersionCurrentFeaturesList.
  ///
  /// In en, this message translates to:
  /// **'Messaging, presence'**
  String get axiVersionCurrentFeaturesList;

  /// No description provided for @axiVersionComingNext.
  ///
  /// In en, this message translates to:
  /// **'Coming next:'**
  String get axiVersionComingNext;

  /// No description provided for @axiVersionComingNextList.
  ///
  /// In en, this message translates to:
  /// **'Groupchat, multimedia'**
  String get axiVersionComingNextList;

  /// No description provided for @commonMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get commonMoreOptions;

  /// No description provided for @commonAreYouSure.
  ///
  /// In en, this message translates to:
  /// **'Are you sure?'**
  String get commonAreYouSure;

  /// No description provided for @commonAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get commonAll;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageGerman.
  ///
  /// In en, this message translates to:
  /// **'Deutsch'**
  String get languageGerman;

  /// No description provided for @languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageFrench.
  ///
  /// In en, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// No description provided for @languageChineseSimplified.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageChineseSimplified;

  /// No description provided for @languageChineseHongKong.
  ///
  /// In en, this message translates to:
  /// **'繁體中文 (香港)'**
  String get languageChineseHongKong;

  /// No description provided for @languageSystemShort.
  ///
  /// In en, this message translates to:
  /// **'SYS'**
  String get languageSystemShort;

  /// No description provided for @languageEnglishShort.
  ///
  /// In en, this message translates to:
  /// **'EN'**
  String get languageEnglishShort;

  /// No description provided for @languageGermanShort.
  ///
  /// In en, this message translates to:
  /// **'DE'**
  String get languageGermanShort;

  /// No description provided for @languageSpanishShort.
  ///
  /// In en, this message translates to:
  /// **'ES'**
  String get languageSpanishShort;

  /// No description provided for @languageFrenchShort.
  ///
  /// In en, this message translates to:
  /// **'FR'**
  String get languageFrenchShort;

  /// No description provided for @languageChineseSimplifiedShort.
  ///
  /// In en, this message translates to:
  /// **'ZH'**
  String get languageChineseSimplifiedShort;

  /// No description provided for @languageChineseHongKongShort.
  ///
  /// In en, this message translates to:
  /// **'ZH-HK'**
  String get languageChineseHongKongShort;

  /// No description provided for @languageSystemFlag.
  ///
  /// In en, this message translates to:
  /// **'🌐'**
  String get languageSystemFlag;

  /// No description provided for @languageEnglishFlag.
  ///
  /// In en, this message translates to:
  /// **'🇺🇸'**
  String get languageEnglishFlag;

  /// No description provided for @languageGermanFlag.
  ///
  /// In en, this message translates to:
  /// **'🇩🇪'**
  String get languageGermanFlag;

  /// No description provided for @languageSpanishFlag.
  ///
  /// In en, this message translates to:
  /// **'🇪🇸'**
  String get languageSpanishFlag;

  /// No description provided for @languageFrenchFlag.
  ///
  /// In en, this message translates to:
  /// **'🇫🇷'**
  String get languageFrenchFlag;

  /// No description provided for @languageChineseSimplifiedFlag.
  ///
  /// In en, this message translates to:
  /// **'🇨🇳'**
  String get languageChineseSimplifiedFlag;

  /// No description provided for @languageChineseHongKongFlag.
  ///
  /// In en, this message translates to:
  /// **'🇭🇰'**
  String get languageChineseHongKongFlag;

  /// No description provided for @transferStageSelecting.
  ///
  /// In en, this message translates to:
  /// **'Choose destination'**
  String get transferStageSelecting;

  /// No description provided for @transferStageReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get transferStageReading;

  /// No description provided for @transferStageDecoding.
  ///
  /// In en, this message translates to:
  /// **'Decoding'**
  String get transferStageDecoding;

  /// No description provided for @transferStagePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get transferStagePreparing;

  /// No description provided for @transferStageEncoding.
  ///
  /// In en, this message translates to:
  /// **'Encoding'**
  String get transferStageEncoding;

  /// No description provided for @transferStageWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing'**
  String get transferStageWriting;

  /// No description provided for @transferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transferCancelled;

  /// No description provided for @transferSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get transferSaved;

  /// No description provided for @transferReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace existing file?'**
  String get transferReplaceTitle;

  /// No description provided for @transferReplaceMessage.
  ///
  /// In en, this message translates to:
  /// **'Replacing this file will permanently remove its current contents.\n{path}'**
  String transferReplaceMessage(String path);

  /// No description provided for @transferReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get transferReplace;

  /// No description provided for @transferOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get transferOpenFolder;

  /// No description provided for @transferOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the saved file or folder.'**
  String get transferOpenFailed;

  /// No description provided for @transferOpenInFiles.
  ///
  /// In en, this message translates to:
  /// **'Open in the Files app.\n{filename}'**
  String transferOpenInFiles(String filename);

  /// No description provided for @transferFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to save'**
  String get transferFailed;

  /// No description provided for @calendarImportFormatsDescription.
  ///
  /// In en, this message translates to:
  /// **'Import .ics calendars or restore an Axichat .json backup.'**
  String get calendarImportFormatsDescription;

  /// No description provided for @calendarExportIcsDescription.
  ///
  /// In en, this message translates to:
  /// **'Use in other calendar apps.'**
  String get calendarExportIcsDescription;

  /// No description provided for @calendarBackupJsonDescription.
  ///
  /// In en, this message translates to:
  /// **'Fuller Axichat backup for restoration here.'**
  String get calendarBackupJsonDescription;

  /// No description provided for @calendarTransferNoDataExport.
  ///
  /// In en, this message translates to:
  /// **'No calendar data available to export.'**
  String get calendarTransferNoDataExport;

  /// No description provided for @calendarTransferExportSubject.
  ///
  /// In en, this message translates to:
  /// **'Axichat calendar export'**
  String get calendarTransferExportSubject;

  /// No description provided for @calendarTransferExportText.
  ///
  /// In en, this message translates to:
  /// **'Axichat calendar export ({format})'**
  String calendarTransferExportText(String format);

  /// No description provided for @calendarTransferExportReady.
  ///
  /// In en, this message translates to:
  /// **'Export saved.'**
  String get calendarTransferExportReady;

  /// No description provided for @calendarTransferExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export calendar: {error}'**
  String calendarTransferExportFailed(String error);

  /// No description provided for @calendarTransferImportWarning.
  ///
  /// In en, this message translates to:
  /// **'Import adds new items and applies saved changes to matching items. Matching items may be updated or removed.'**
  String get calendarTransferImportWarning;

  /// No description provided for @calendarTransferImportConfirm.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get calendarTransferImportConfirm;

  /// No description provided for @calendarTransferFileAccessFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to access the selected file.'**
  String get calendarTransferFileAccessFailed;

  /// No description provided for @calendarTransferNoDataImport.
  ///
  /// In en, this message translates to:
  /// **'No calendar data detected in the selected file.'**
  String get calendarTransferNoDataImport;

  /// No description provided for @calendarTransferImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed to apply changes.'**
  String get calendarTransferImportFailed;

  /// No description provided for @calendarTransferImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported calendar data.'**
  String get calendarTransferImportSuccess;

  /// No description provided for @calendarTransferNoTasksDetected.
  ///
  /// In en, this message translates to:
  /// **'No tasks detected in the selected file.'**
  String get calendarTransferNoTasksDetected;

  /// No description provided for @calendarTransferImportTasksSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} task{count, plural, one{} other{s}}.'**
  String calendarTransferImportTasksSuccess(int count);

  /// No description provided for @calendarTransferImportFailedWithError.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String calendarTransferImportFailedWithError(String error);

  /// No description provided for @calendarAvailabilityWindowsTitle.
  ///
  /// In en, this message translates to:
  /// **'Availability windows'**
  String get calendarAvailabilityWindowsTitle;

  /// No description provided for @calendarAvailabilityWindowsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Define the time ranges you want to share.'**
  String get calendarAvailabilityWindowsSubtitle;

  /// No description provided for @calendarAvailabilityWindowsLabel.
  ///
  /// In en, this message translates to:
  /// **'Windows'**
  String get calendarAvailabilityWindowsLabel;

  /// No description provided for @calendarAvailabilityNoWindows.
  ///
  /// In en, this message translates to:
  /// **'No windows yet.'**
  String get calendarAvailabilityNoWindows;

  /// No description provided for @calendarAvailabilityWindowLabel.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get calendarAvailabilityWindowLabel;

  /// No description provided for @calendarAvailabilitySummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get calendarAvailabilitySummaryLabel;

  /// No description provided for @calendarAvailabilitySummaryHint.
  ///
  /// In en, this message translates to:
  /// **'Optional label'**
  String get calendarAvailabilitySummaryHint;

  /// No description provided for @calendarAvailabilityNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get calendarAvailabilityNotesLabel;

  /// No description provided for @calendarAvailabilityNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Optional details'**
  String get calendarAvailabilityNotesHint;

  /// No description provided for @calendarAvailabilityAddWindow.
  ///
  /// In en, this message translates to:
  /// **'Add window'**
  String get calendarAvailabilityAddWindow;

  /// No description provided for @calendarAvailabilitySaveWindows.
  ///
  /// In en, this message translates to:
  /// **'Save windows'**
  String get calendarAvailabilitySaveWindows;

  /// No description provided for @calendarAvailabilityEmptyWindowsError.
  ///
  /// In en, this message translates to:
  /// **'Add at least one availability window.'**
  String get calendarAvailabilityEmptyWindowsError;

  /// No description provided for @calendarAvailabilityInvalidRangeError.
  ///
  /// In en, this message translates to:
  /// **'Check the window ranges before saving.'**
  String get calendarAvailabilityInvalidRangeError;

  /// No description provided for @calendarTaskShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share task'**
  String get calendarTaskShareTitle;

  /// No description provided for @calendarTaskShareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send this task to a chat.'**
  String get calendarTaskShareSubtitle;

  /// No description provided for @calendarTaskShareTarget.
  ///
  /// In en, this message translates to:
  /// **'Share with'**
  String get calendarTaskShareTarget;

  /// No description provided for @calendarTaskShareMissingChats.
  ///
  /// In en, this message translates to:
  /// **'No chats available.'**
  String get calendarTaskShareMissingChats;

  /// No description provided for @calendarTaskShareMissingRecipient.
  ///
  /// In en, this message translates to:
  /// **'Select a chat to share with.'**
  String get calendarTaskShareMissingRecipient;

  /// No description provided for @calendarTaskShareServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Calendar sharing is unavailable.'**
  String get calendarTaskShareServiceUnavailable;

  /// No description provided for @calendarTaskShareSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to share task.'**
  String get calendarTaskShareSendFailed;

  /// No description provided for @calendarTaskShareSuccess.
  ///
  /// In en, this message translates to:
  /// **'Task shared.'**
  String get calendarTaskShareSuccess;

  /// No description provided for @commonTimeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get commonTimeJustNow;

  /// No description provided for @commonTimeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min{count, plural, one{} other{s}} ago'**
  String commonTimeMinutesAgo(int count);

  /// No description provided for @commonTimeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} hour{count, plural, one{} other{s}} ago'**
  String commonTimeHoursAgo(int count);

  /// No description provided for @commonTimeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} day{count, plural, one{} other{s}} ago'**
  String commonTimeDaysAgo(int count);

  /// No description provided for @commonTimeWeeksAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} week{count, plural, one{} other{s}} ago'**
  String commonTimeWeeksAgo(int count);

  /// No description provided for @commonTimeMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'Months ago'**
  String get commonTimeMonthsAgo;

  /// No description provided for @connectivityStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connectivityStatusConnected;

  /// No description provided for @connectivityStatusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connectivityStatusConnecting;

  /// No description provided for @connectivityStatusNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected.'**
  String get connectivityStatusNotConnected;

  /// No description provided for @connectivityStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to connect.'**
  String get connectivityStatusFailed;

  /// No description provided for @commonShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get commonShare;

  /// No description provided for @commonRecipients.
  ///
  /// In en, this message translates to:
  /// **'Recipients'**
  String get commonRecipients;

  /// No description provided for @commonRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'{start} - {end}'**
  String commonRangeLabel(String start, String end);

  /// No description provided for @commonOwnerFallback.
  ///
  /// In en, this message translates to:
  /// **'owner'**
  String get commonOwnerFallback;

  /// No description provided for @commonDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min{count, plural, one{} other{s}}'**
  String commonDurationMinutes(int count);

  /// No description provided for @commonDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{count} hour{count, plural, one{} other{s}}'**
  String commonDurationHours(int count);

  /// No description provided for @commonDurationMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{count}m'**
  String commonDurationMinutesShort(int count);

  /// No description provided for @commonDurationHoursShort.
  ///
  /// In en, this message translates to:
  /// **'{count}h'**
  String commonDurationHoursShort(int count);

  /// No description provided for @commonDateTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'{date} · {time}'**
  String commonDateTimeLabel(String date, String time);

  /// No description provided for @calendarAvailabilityShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share availability'**
  String get calendarAvailabilityShareTitle;

  /// No description provided for @calendarAvailabilityShareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick a range, edit free/busy, then share.'**
  String get calendarAvailabilityShareSubtitle;

  /// No description provided for @calendarAvailabilityShareChatSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick a range, edit free/busy, then share in this chat.'**
  String get calendarAvailabilityShareChatSubtitle;

  /// No description provided for @calendarAvailabilityShareRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get calendarAvailabilityShareRangeLabel;

  /// No description provided for @calendarAvailabilityShareEditHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to split, drag to resize, or toggle free/busy.'**
  String get calendarAvailabilityShareEditHint;

  /// No description provided for @calendarAvailabilityShareSavePreset.
  ///
  /// In en, this message translates to:
  /// **'Save as preset'**
  String get calendarAvailabilityShareSavePreset;

  /// No description provided for @calendarAvailabilitySharePresetNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Save free/busy sheet'**
  String get calendarAvailabilitySharePresetNameTitle;

  /// No description provided for @calendarAvailabilitySharePresetNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get calendarAvailabilitySharePresetNameLabel;

  /// No description provided for @calendarAvailabilitySharePresetNameHint.
  ///
  /// In en, this message translates to:
  /// **'Team hours'**
  String get calendarAvailabilitySharePresetNameHint;

  /// No description provided for @calendarAvailabilitySharePresetNameMissing.
  ///
  /// In en, this message translates to:
  /// **'Enter a name to save this sheet.'**
  String get calendarAvailabilitySharePresetNameMissing;

  /// No description provided for @calendarAvailabilityShareInvalidRange.
  ///
  /// In en, this message translates to:
  /// **'Select a valid range to share.'**
  String get calendarAvailabilityShareInvalidRange;

  /// No description provided for @calendarAvailabilityShareMissingJid.
  ///
  /// In en, this message translates to:
  /// **'Calendar sharing is unavailable.'**
  String get calendarAvailabilityShareMissingJid;

  /// No description provided for @calendarAvailabilityShareRecipientsRequired.
  ///
  /// In en, this message translates to:
  /// **'Select at least one recipient.'**
  String get calendarAvailabilityShareRecipientsRequired;

  /// No description provided for @calendarAvailabilityShareMissingChats.
  ///
  /// In en, this message translates to:
  /// **'No chats available.'**
  String get calendarAvailabilityShareMissingChats;

  /// No description provided for @calendarAvailabilityShareLockedChatUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Availability cannot be sent to Notes.'**
  String get calendarAvailabilityShareLockedChatUnavailable;

  /// No description provided for @calendarAvailabilityShareSuccess.
  ///
  /// In en, this message translates to:
  /// **'Availability shared.'**
  String get calendarAvailabilityShareSuccess;

  /// No description provided for @calendarAvailabilityShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to share availability.'**
  String get calendarAvailabilityShareFailed;

  /// No description provided for @calendarAvailabilityShareUnresolvedTimeZone.
  ///
  /// In en, this message translates to:
  /// **'This calendar\'s time zone could not be resolved. Nothing was sent.'**
  String get calendarAvailabilityShareUnresolvedTimeZone;

  /// No description provided for @calendarAvailabilityShareNonAbsoluteTime.
  ///
  /// In en, this message translates to:
  /// **'Availability can only be shared with absolute dates and times.'**
  String get calendarAvailabilityShareNonAbsoluteTime;

  /// No description provided for @calendarAvailabilitySharePartialFailure.
  ///
  /// In en, this message translates to:
  /// **'Some shares failed to send.'**
  String get calendarAvailabilitySharePartialFailure;

  /// No description provided for @calendarAvailabilitySharePresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Recent sheets'**
  String get calendarAvailabilitySharePresetLabel;

  /// No description provided for @calendarAvailabilitySharePresetEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recent sheets yet.'**
  String get calendarAvailabilitySharePresetEmpty;

  /// No description provided for @calendarAvailabilityShareRecentPreset.
  ///
  /// In en, this message translates to:
  /// **'Shared {range}'**
  String calendarAvailabilityShareRecentPreset(String range);

  /// No description provided for @calendarAvailabilityPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'No availability intervals.'**
  String get calendarAvailabilityPreviewEmpty;

  /// No description provided for @calendarAvailabilityPreviewMore.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String calendarAvailabilityPreviewMore(int count);

  /// No description provided for @calendarTaskTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a task title before continuing.'**
  String get calendarTaskTitleRequired;

  /// No description provided for @calendarTaskTitleTooLong.
  ///
  /// In en, this message translates to:
  /// **'Task title is too long. Please use fewer than {max} characters.'**
  String calendarTaskTitleTooLong(int max);

  /// No description provided for @calendarTaskTitleLimitWarning.
  ///
  /// In en, this message translates to:
  /// **'Task titles are limited to {max} characters. Shorten this text or move details into the description before saving.'**
  String calendarTaskTitleLimitWarning(int max);

  /// No description provided for @calendarTaskTitleCharacterCount.
  ///
  /// In en, this message translates to:
  /// **'{count} / {limit} characters'**
  String calendarTaskTitleCharacterCount(int count, int limit);

  /// No description provided for @axiVersionWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Axichat'**
  String get axiVersionWelcomeTitle;

  /// No description provided for @axiVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'v{version}'**
  String axiVersionLabel(String version);

  /// No description provided for @axiVersionTagAlpha.
  ///
  /// In en, this message translates to:
  /// **'alpha'**
  String get axiVersionTagAlpha;

  /// No description provided for @calendarSyncWarningSnapshotTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar sync'**
  String get calendarSyncWarningSnapshotTitle;

  /// No description provided for @calendarSyncWarningSnapshotMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar snapshot unavailable. Export your calendar JSON from another device and import it here to restore.'**
  String get calendarSyncWarningSnapshotMessage;

  /// No description provided for @calendarSyncWarningArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar sync'**
  String get calendarSyncWarningArchiveTitle;

  /// No description provided for @calendarSyncWarningArchiveMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar history sync incomplete. Axichat will retry automatically.'**
  String get calendarSyncWarningArchiveMessage;

  /// No description provided for @commonLabelValue.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String commonLabelValue(String label, String value);

  /// No description provided for @calendarAvailabilityRequestTitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Requested time'**
  String get calendarAvailabilityRequestTitleFallback;

  /// No description provided for @calendarAvailabilityShareFallback.
  ///
  /// In en, this message translates to:
  /// **'Shared availability'**
  String get calendarAvailabilityShareFallback;

  /// No description provided for @calendarAvailabilityRequestFallback.
  ///
  /// In en, this message translates to:
  /// **'Availability request'**
  String get calendarAvailabilityRequestFallback;

  /// No description provided for @calendarAvailabilityResponseAcceptedFallback.
  ///
  /// In en, this message translates to:
  /// **'Availability accepted'**
  String get calendarAvailabilityResponseAcceptedFallback;

  /// No description provided for @calendarAvailabilityResponseDeclinedFallback.
  ///
  /// In en, this message translates to:
  /// **'Availability declined'**
  String get calendarAvailabilityResponseDeclinedFallback;

  /// No description provided for @calendarFreeBusyFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get calendarFreeBusyFree;

  /// No description provided for @calendarFreeBusyBusy.
  ///
  /// In en, this message translates to:
  /// **'Busy'**
  String get calendarFreeBusyBusy;

  /// No description provided for @calendarFreeBusyTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get calendarFreeBusyTentative;

  /// No description provided for @calendarFreeBusyEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit availability'**
  String get calendarFreeBusyEditTitle;

  /// No description provided for @calendarFreeBusyEditSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust the time range and status.'**
  String get calendarFreeBusyEditSubtitle;

  /// No description provided for @calendarFreeBusyToggleLabel.
  ///
  /// In en, this message translates to:
  /// **'Free/Busy'**
  String get calendarFreeBusyToggleLabel;

  /// No description provided for @calendarFreeBusySplitLabel.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get calendarFreeBusySplitLabel;

  /// No description provided for @calendarFreeBusySplitTooltip.
  ///
  /// In en, this message translates to:
  /// **'Split segment'**
  String get calendarFreeBusySplitTooltip;

  /// No description provided for @calendarFreeBusyMarkFree.
  ///
  /// In en, this message translates to:
  /// **'Mark free'**
  String get calendarFreeBusyMarkFree;

  /// No description provided for @calendarFreeBusyMarkBusy.
  ///
  /// In en, this message translates to:
  /// **'Mark busy'**
  String get calendarFreeBusyMarkBusy;

  /// No description provided for @calendarFreeBusyRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get calendarFreeBusyRangeLabel;

  /// No description provided for @commonWeekdayDayLabel.
  ///
  /// In en, this message translates to:
  /// **'{weekday} {day}'**
  String commonWeekdayDayLabel(String weekday, int day);

  /// No description provided for @calendarFragmentChecklistLabel.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get calendarFragmentChecklistLabel;

  /// No description provided for @calendarFragmentChecklistSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get calendarFragmentChecklistSeparator;

  /// No description provided for @calendarFragmentChecklistSummary.
  ///
  /// In en, this message translates to:
  /// **'Checklist: {summary}'**
  String calendarFragmentChecklistSummary(String summary);

  /// No description provided for @calendarFragmentChecklistSummaryMore.
  ///
  /// In en, this message translates to:
  /// **'Checklist: {summary} and {count} more'**
  String calendarFragmentChecklistSummaryMore(String summary, int count);

  /// No description provided for @calendarFragmentRemindersLabel.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get calendarFragmentRemindersLabel;

  /// No description provided for @calendarFragmentReminderStartSummary.
  ///
  /// In en, this message translates to:
  /// **'Start: {summary}'**
  String calendarFragmentReminderStartSummary(String summary);

  /// No description provided for @calendarFragmentReminderDeadlineSummary.
  ///
  /// In en, this message translates to:
  /// **'Deadline: {summary}'**
  String calendarFragmentReminderDeadlineSummary(String summary);

  /// No description provided for @calendarFragmentRemindersSummary.
  ///
  /// In en, this message translates to:
  /// **'Reminders: {summary}'**
  String calendarFragmentRemindersSummary(String summary);

  /// No description provided for @calendarFragmentReminderSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get calendarFragmentReminderSeparator;

  /// No description provided for @calendarFragmentEventTitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Untitled event'**
  String get calendarFragmentEventTitleFallback;

  /// No description provided for @calendarFragmentDayEventSummary.
  ///
  /// In en, this message translates to:
  /// **'{title} (Day event: {range})'**
  String calendarFragmentDayEventSummary(String title, String range);

  /// No description provided for @calendarFragmentFreeBusySummary.
  ///
  /// In en, this message translates to:
  /// **'{label} (Window: {range})'**
  String calendarFragmentFreeBusySummary(String label, String range);

  /// No description provided for @calendarFragmentCriticalPathLabel.
  ///
  /// In en, this message translates to:
  /// **'Critical path'**
  String get calendarFragmentCriticalPathLabel;

  /// No description provided for @calendarFragmentCriticalPathSummary.
  ///
  /// In en, this message translates to:
  /// **'Critical path: {name}'**
  String calendarFragmentCriticalPathSummary(String name);

  /// No description provided for @calendarFragmentCriticalPathProgress.
  ///
  /// In en, this message translates to:
  /// **'{completed}/{total} done'**
  String calendarFragmentCriticalPathProgress(int completed, int total);

  /// No description provided for @calendarFragmentCriticalPathDetail.
  ///
  /// In en, this message translates to:
  /// **'{name} (Critical path: {progress})'**
  String calendarFragmentCriticalPathDetail(String name, String progress);

  /// No description provided for @calendarFragmentAvailabilitySummary.
  ///
  /// In en, this message translates to:
  /// **'{summary} (Availability: {range})'**
  String calendarFragmentAvailabilitySummary(String summary, String range);

  /// No description provided for @calendarFragmentAvailabilityFallback.
  ///
  /// In en, this message translates to:
  /// **'Availability: {range}'**
  String calendarFragmentAvailabilityFallback(String range);

  /// No description provided for @calendarMonthOverflowMore.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String calendarMonthOverflowMore(int count);

  /// No description provided for @commonPercentLabel.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String commonPercentLabel(int value);

  /// No description provided for @commonStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get commonStart;

  /// No description provided for @commonEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get commonEnd;

  /// No description provided for @commonSelectStart.
  ///
  /// In en, this message translates to:
  /// **'Select start'**
  String get commonSelectStart;

  /// No description provided for @commonSelectEnd.
  ///
  /// In en, this message translates to:
  /// **'Select end'**
  String get commonSelectEnd;

  /// No description provided for @commonTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get commonTimeLabel;

  /// No description provided for @commonListSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get commonListSeparator;

  /// No description provided for @commonClauseSeparator.
  ///
  /// In en, this message translates to:
  /// **'; '**
  String get commonClauseSeparator;

  /// No description provided for @commonSentenceSeparator.
  ///
  /// In en, this message translates to:
  /// **'. '**
  String get commonSentenceSeparator;

  /// No description provided for @commonSentenceTerminator.
  ///
  /// In en, this message translates to:
  /// **'.'**
  String get commonSentenceTerminator;

  /// No description provided for @commonListAnd.
  ///
  /// In en, this message translates to:
  /// **'{head} and {tail}'**
  String commonListAnd(String head, String tail);

  /// No description provided for @calendarAlarmsTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarms'**
  String get calendarAlarmsTitle;

  /// No description provided for @calendarAlarmsHelper.
  ///
  /// In en, this message translates to:
  /// **'Reminders are exported as display alarms.'**
  String get calendarAlarmsHelper;

  /// No description provided for @calendarAlarmsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No alarms yet'**
  String get calendarAlarmsEmpty;

  /// No description provided for @calendarAlarmAddTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add alarm'**
  String get calendarAlarmAddTooltip;

  /// No description provided for @calendarAlarmRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove alarm'**
  String get calendarAlarmRemoveTooltip;

  /// No description provided for @calendarAlarmItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Alarm {index}'**
  String calendarAlarmItemLabel(int index);

  /// No description provided for @calendarAlarmActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get calendarAlarmActionLabel;

  /// No description provided for @calendarAlarmActionDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get calendarAlarmActionDisplay;

  /// No description provided for @calendarAlarmActionAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get calendarAlarmActionAudio;

  /// No description provided for @calendarAlarmActionEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get calendarAlarmActionEmail;

  /// No description provided for @calendarAlarmActionProcedure.
  ///
  /// In en, this message translates to:
  /// **'Procedure'**
  String get calendarAlarmActionProcedure;

  /// No description provided for @calendarAlarmActionProcedureHelper.
  ///
  /// In en, this message translates to:
  /// **'Procedure alarm actions are not imported.'**
  String get calendarAlarmActionProcedureHelper;

  /// No description provided for @calendarAlarmTriggerLabel.
  ///
  /// In en, this message translates to:
  /// **'Trigger'**
  String get calendarAlarmTriggerLabel;

  /// No description provided for @calendarAlarmTriggerRelative.
  ///
  /// In en, this message translates to:
  /// **'Relative'**
  String get calendarAlarmTriggerRelative;

  /// No description provided for @calendarAlarmTriggerAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Absolute'**
  String get calendarAlarmTriggerAbsolute;

  /// No description provided for @calendarAlarmAbsolutePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Pick date and time'**
  String get calendarAlarmAbsolutePlaceholder;

  /// No description provided for @calendarAlarmRelativeToLabel.
  ///
  /// In en, this message translates to:
  /// **'Relative to'**
  String get calendarAlarmRelativeToLabel;

  /// No description provided for @calendarAlarmRelativeToStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get calendarAlarmRelativeToStart;

  /// No description provided for @calendarAlarmRelativeToEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get calendarAlarmRelativeToEnd;

  /// No description provided for @calendarAlarmDirectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get calendarAlarmDirectionLabel;

  /// No description provided for @calendarAlarmDirectionBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get calendarAlarmDirectionBefore;

  /// No description provided for @calendarAlarmDirectionAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get calendarAlarmDirectionAfter;

  /// No description provided for @calendarAlarmOffsetLabel.
  ///
  /// In en, this message translates to:
  /// **'Offset'**
  String get calendarAlarmOffsetLabel;

  /// No description provided for @calendarAlarmOffsetHint.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get calendarAlarmOffsetHint;

  /// No description provided for @calendarAlarmRepeatLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get calendarAlarmRepeatLabel;

  /// No description provided for @calendarAlarmRepeatCountHint.
  ///
  /// In en, this message translates to:
  /// **'Times'**
  String get calendarAlarmRepeatCountHint;

  /// No description provided for @calendarAlarmRepeatEveryLabel.
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get calendarAlarmRepeatEveryLabel;

  /// No description provided for @calendarAlarmRecipientsLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipients'**
  String get calendarAlarmRecipientsLabel;

  /// No description provided for @calendarAlarmRecipientAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Add email'**
  String get calendarAlarmRecipientAddressHint;

  /// No description provided for @calendarAlarmRecipientNameHint.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get calendarAlarmRecipientNameHint;

  /// No description provided for @calendarAlarmRecipientRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove recipient'**
  String get calendarAlarmRecipientRemoveTooltip;

  /// No description provided for @calendarAlarmRecipientDisplay.
  ///
  /// In en, this message translates to:
  /// **'{name} <{address}>'**
  String calendarAlarmRecipientDisplay(String name, String address);

  /// No description provided for @calendarAlarmAcknowledgedLabel.
  ///
  /// In en, this message translates to:
  /// **'Acknowledged'**
  String get calendarAlarmAcknowledgedLabel;

  /// No description provided for @calendarAlarmUnitMinutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get calendarAlarmUnitMinutes;

  /// No description provided for @calendarAlarmUnitHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get calendarAlarmUnitHours;

  /// No description provided for @calendarAlarmUnitDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get calendarAlarmUnitDays;

  /// No description provided for @calendarAlarmUnitWeeks.
  ///
  /// In en, this message translates to:
  /// **'Weeks'**
  String get calendarAlarmUnitWeeks;

  /// No description provided for @taskShareTitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Untitled task'**
  String get taskShareTitleFallback;

  /// No description provided for @taskShareTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Task \"{title}\"'**
  String taskShareTitleLabel(String title);

  /// No description provided for @taskShareTitleWithQualifiers.
  ///
  /// In en, this message translates to:
  /// **'Task \"{title}\" ({qualifiers})'**
  String taskShareTitleWithQualifiers(String title, String qualifiers);

  /// No description provided for @taskShareQualifierDone.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get taskShareQualifierDone;

  /// No description provided for @taskSharePriorityImportant.
  ///
  /// In en, this message translates to:
  /// **'important'**
  String get taskSharePriorityImportant;

  /// No description provided for @taskSharePriorityUrgent.
  ///
  /// In en, this message translates to:
  /// **'urgent'**
  String get taskSharePriorityUrgent;

  /// No description provided for @taskSharePriorityCritical.
  ///
  /// In en, this message translates to:
  /// **'critical'**
  String get taskSharePriorityCritical;

  /// No description provided for @taskShareLocationClause.
  ///
  /// In en, this message translates to:
  /// **' at {location}'**
  String taskShareLocationClause(String location);

  /// No description provided for @taskShareScheduleNoTime.
  ///
  /// In en, this message translates to:
  /// **' with no set time'**
  String get taskShareScheduleNoTime;

  /// No description provided for @taskShareScheduleSameDay.
  ///
  /// In en, this message translates to:
  /// **' on {date} from {startTime} to {endTime}'**
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  );

  /// No description provided for @taskShareScheduleRange.
  ///
  /// In en, this message translates to:
  /// **' from {startDateTime} to {endDateTime}'**
  String taskShareScheduleRange(String startDateTime, String endDateTime);

  /// No description provided for @taskShareScheduleStartDuration.
  ///
  /// In en, this message translates to:
  /// **' on {date} at {time} for {duration}'**
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  );

  /// No description provided for @taskShareScheduleStart.
  ///
  /// In en, this message translates to:
  /// **' on {date} at {time}'**
  String taskShareScheduleStart(String date, String time);

  /// No description provided for @taskShareScheduleEnding.
  ///
  /// In en, this message translates to:
  /// **' ending {dateTime}'**
  String taskShareScheduleEnding(String dateTime);

  /// No description provided for @taskShareRecurrenceEveryOtherDay.
  ///
  /// In en, this message translates to:
  /// **' every other day'**
  String get taskShareRecurrenceEveryOtherDay;

  /// No description provided for @taskShareRecurrenceEveryDays.
  ///
  /// In en, this message translates to:
  /// **' every {count, plural, one{day} other{{count} days}}'**
  String taskShareRecurrenceEveryDays(int count);

  /// No description provided for @taskShareRecurrenceEveryWeekdays.
  ///
  /// In en, this message translates to:
  /// **' every {count, plural, one{weekday} other{{count} weekdays}}'**
  String taskShareRecurrenceEveryWeekdays(int count);

  /// No description provided for @taskShareRecurrenceEveryWeeks.
  ///
  /// In en, this message translates to:
  /// **' every {count, plural, one{week} other{{count} weeks}}'**
  String taskShareRecurrenceEveryWeeks(int count);

  /// No description provided for @taskShareRecurrenceEveryMonths.
  ///
  /// In en, this message translates to:
  /// **' every {count, plural, one{month} other{{count} months}}'**
  String taskShareRecurrenceEveryMonths(int count);

  /// No description provided for @taskShareRecurrenceEveryOtherYear.
  ///
  /// In en, this message translates to:
  /// **' every other year'**
  String get taskShareRecurrenceEveryOtherYear;

  /// No description provided for @taskShareRecurrenceEveryYears.
  ///
  /// In en, this message translates to:
  /// **' every {count, plural, one{year} other{{count} years}}'**
  String taskShareRecurrenceEveryYears(int count);

  /// No description provided for @taskShareRecurrenceOnDays.
  ///
  /// In en, this message translates to:
  /// **' on {days}'**
  String taskShareRecurrenceOnDays(String days);

  /// No description provided for @taskShareRecurrenceUntil.
  ///
  /// In en, this message translates to:
  /// **' until {date}'**
  String taskShareRecurrenceUntil(String date);

  /// No description provided for @taskShareRecurrenceCount.
  ///
  /// In en, this message translates to:
  /// **' for {count} occurrences'**
  String taskShareRecurrenceCount(int count);

  /// No description provided for @taskShareDeadlineClause.
  ///
  /// In en, this message translates to:
  /// **', due by {dateTime}'**
  String taskShareDeadlineClause(String dateTime);

  /// No description provided for @taskShareNotesClause.
  ///
  /// In en, this message translates to:
  /// **' Notes: {notes}.'**
  String taskShareNotesClause(String notes);

  /// No description provided for @taskShareChangesClause.
  ///
  /// In en, this message translates to:
  /// **' Changes: {changes}'**
  String taskShareChangesClause(String changes);

  /// No description provided for @taskShareOverrideMoveTo.
  ///
  /// In en, this message translates to:
  /// **'move to {dateTime}'**
  String taskShareOverrideMoveTo(String dateTime);

  /// No description provided for @taskShareOverrideDuration.
  ///
  /// In en, this message translates to:
  /// **'for {duration}'**
  String taskShareOverrideDuration(String duration);

  /// No description provided for @taskShareOverrideEndAt.
  ///
  /// In en, this message translates to:
  /// **'end at {dateTime}'**
  String taskShareOverrideEndAt(String dateTime);

  /// No description provided for @taskShareOverridePriority.
  ///
  /// In en, this message translates to:
  /// **'priority {priority}'**
  String taskShareOverridePriority(String priority);

  /// No description provided for @taskShareOverrideCancelled.
  ///
  /// In en, this message translates to:
  /// **'cancelled'**
  String get taskShareOverrideCancelled;

  /// No description provided for @taskShareOverrideDone.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get taskShareOverrideDone;

  /// No description provided for @taskShareOverrideRenameTo.
  ///
  /// In en, this message translates to:
  /// **'rename to \"{title}\"'**
  String taskShareOverrideRenameTo(String title);

  /// No description provided for @taskShareOverrideNotes.
  ///
  /// In en, this message translates to:
  /// **'notes \"{notes}\"'**
  String taskShareOverrideNotes(String notes);

  /// No description provided for @taskShareOverrideLocation.
  ///
  /// In en, this message translates to:
  /// **'location \"{location}\"'**
  String taskShareOverrideLocation(String location);

  /// No description provided for @taskShareOverrideNoChanges.
  ///
  /// In en, this message translates to:
  /// **'no changes'**
  String get taskShareOverrideNoChanges;

  /// No description provided for @taskShareOverrideSegment.
  ///
  /// In en, this message translates to:
  /// **'On {dateTime}: {actions}'**
  String taskShareOverrideSegment(String dateTime, String actions);

  /// No description provided for @calendarTaskCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Task copied to clipboard'**
  String get calendarTaskCopiedToClipboard;

  /// No description provided for @calendarTaskSplitRequiresSchedule.
  ///
  /// In en, this message translates to:
  /// **'Task must be scheduled to use split.'**
  String get calendarTaskSplitRequiresSchedule;

  /// No description provided for @calendarTaskSplitTooShort.
  ///
  /// In en, this message translates to:
  /// **'Task is too short to split.'**
  String get calendarTaskSplitTooShort;

  /// No description provided for @calendarTaskSplitUnable.
  ///
  /// In en, this message translates to:
  /// **'Unable to split task at that time.'**
  String get calendarTaskSplitUnable;

  /// No description provided for @calendarDayEventsLabel.
  ///
  /// In en, this message translates to:
  /// **'Day events'**
  String get calendarDayEventsLabel;

  /// No description provided for @calendarCompletedLabel.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get calendarCompletedLabel;

  /// No description provided for @calendarDeadlineDueToday.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get calendarDeadlineDueToday;

  /// No description provided for @calendarDeadlineDueTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Due tomorrow'**
  String get calendarDeadlineDueTomorrow;

  /// No description provided for @calendarExportTasksFilePrefix.
  ///
  /// In en, this message translates to:
  /// **'axichat_tasks'**
  String get calendarExportTasksFilePrefix;

  /// No description provided for @chatTaskViewTitle.
  ///
  /// In en, this message translates to:
  /// **'Task details'**
  String get chatTaskViewTitle;

  /// No description provided for @chatTaskViewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar attachment.'**
  String get chatTaskViewSubtitle;

  /// No description provided for @chatTaskViewPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get chatTaskViewPreviewLabel;

  /// No description provided for @chatTaskViewActionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Task actions'**
  String get chatTaskViewActionsLabel;

  /// No description provided for @chatTaskViewCopyLabel.
  ///
  /// In en, this message translates to:
  /// **'Copy to calendar'**
  String get chatTaskViewCopyLabel;

  /// No description provided for @chatTaskCopyTitle.
  ///
  /// In en, this message translates to:
  /// **'Copy task'**
  String get chatTaskCopyTitle;

  /// No description provided for @chatTaskCopySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which calendars should receive it.'**
  String get chatTaskCopySubtitle;

  /// No description provided for @chatTaskCopyPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get chatTaskCopyPreviewLabel;

  /// No description provided for @chatTaskCopyCalendarsLabel.
  ///
  /// In en, this message translates to:
  /// **'Calendars'**
  String get chatTaskCopyCalendarsLabel;

  /// No description provided for @chatTaskCopyPersonalLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to personal calendar'**
  String get chatTaskCopyPersonalLabel;

  /// No description provided for @chatTaskCopyChatLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to chat calendar'**
  String get chatTaskCopyChatLabel;

  /// No description provided for @chatTaskCopyConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get chatTaskCopyConfirmLabel;

  /// No description provided for @chatTaskCopyMissingSelectionMessage.
  ///
  /// In en, this message translates to:
  /// **'Select at least one calendar.'**
  String get chatTaskCopyMissingSelectionMessage;

  /// No description provided for @chatCriticalPathCopyTitle.
  ///
  /// In en, this message translates to:
  /// **'Copy critical path'**
  String get chatCriticalPathCopyTitle;

  /// No description provided for @chatCriticalPathCopySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which calendars should receive it.'**
  String get chatCriticalPathCopySubtitle;

  /// No description provided for @chatCriticalPathCopyPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get chatCriticalPathCopyPreviewLabel;

  /// No description provided for @chatCriticalPathCopyCalendarsLabel.
  ///
  /// In en, this message translates to:
  /// **'Calendars'**
  String get chatCriticalPathCopyCalendarsLabel;

  /// No description provided for @chatCriticalPathCopyPersonalLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to personal calendar'**
  String get chatCriticalPathCopyPersonalLabel;

  /// No description provided for @chatCriticalPathCopyChatLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to chat calendar'**
  String get chatCriticalPathCopyChatLabel;

  /// No description provided for @chatCriticalPathCopyConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get chatCriticalPathCopyConfirmLabel;

  /// No description provided for @chatCriticalPathCopyMissingSelectionMessage.
  ///
  /// In en, this message translates to:
  /// **'Select at least one calendar.'**
  String get chatCriticalPathCopyMissingSelectionMessage;

  /// No description provided for @chatCriticalPathCopyUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar is unavailable.'**
  String get chatCriticalPathCopyUnavailableMessage;

  /// No description provided for @chatCriticalPathCopySuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Critical path copied.'**
  String get chatCriticalPathCopySuccessMessage;

  /// No description provided for @commonBulletLabel.
  ///
  /// In en, this message translates to:
  /// **'• {text}'**
  String commonBulletLabel(String text);

  /// No description provided for @chatFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'Messages shown'**
  String get chatFilterTitle;

  /// No description provided for @chatFilterDirectOnlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Direct only'**
  String get chatFilterDirectOnlyLabel;

  /// No description provided for @chatFilterAllLabel.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get chatFilterAllLabel;

  /// No description provided for @calendarFragmentTaskLabel.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get calendarFragmentTaskLabel;

  /// No description provided for @calendarFragmentDayEventLabel.
  ///
  /// In en, this message translates to:
  /// **'Day event'**
  String get calendarFragmentDayEventLabel;

  /// No description provided for @calendarFragmentFreeBusyLabel.
  ///
  /// In en, this message translates to:
  /// **'Free/busy'**
  String get calendarFragmentFreeBusyLabel;

  /// No description provided for @calendarFragmentAvailabilityLabel.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get calendarFragmentAvailabilityLabel;

  /// No description provided for @calendarFragmentScheduledLabel.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get calendarFragmentScheduledLabel;

  /// No description provided for @calendarFragmentDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get calendarFragmentDueLabel;

  /// No description provided for @calendarFragmentUntitledLabel.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get calendarFragmentUntitledLabel;

  /// No description provided for @calendarFragmentChecklistBullet.
  ///
  /// In en, this message translates to:
  /// **'- '**
  String get calendarFragmentChecklistBullet;

  /// No description provided for @commonAndMoreLabel.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {and 1 more} other {and {count} more}}'**
  String commonAndMoreLabel(int count);

  /// No description provided for @commonBulletSymbol.
  ///
  /// In en, this message translates to:
  /// **'• '**
  String get commonBulletSymbol;

  /// No description provided for @commonLabelSeparator.
  ///
  /// In en, this message translates to:
  /// **': '**
  String get commonLabelSeparator;

  /// No description provided for @commonUnknownLabel.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get commonUnknownLabel;

  /// No description provided for @commonYesLabel.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get commonYesLabel;

  /// No description provided for @commonNoLabel.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get commonNoLabel;

  /// No description provided for @commonBadgeOverflowLabel.
  ///
  /// In en, this message translates to:
  /// **'99+'**
  String get commonBadgeOverflowLabel;

  /// No description provided for @commonEllipsis.
  ///
  /// In en, this message translates to:
  /// **'…'**
  String get commonEllipsis;

  /// No description provided for @chatMessageDetailsSenderLabel.
  ///
  /// In en, this message translates to:
  /// **'Sender address'**
  String get chatMessageDetailsSenderLabel;

  /// No description provided for @chatMessageEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted message'**
  String get chatMessageEncrypted;

  /// No description provided for @chatMessageUnencrypted.
  ///
  /// In en, this message translates to:
  /// **'Unencrypted message'**
  String get chatMessageUnencrypted;

  /// No description provided for @chatMessageDetailsMetadataLabel.
  ///
  /// In en, this message translates to:
  /// **'Message metadata'**
  String get chatMessageDetailsMetadataLabel;

  /// No description provided for @chatMessageDetailsHeadersLabel.
  ///
  /// In en, this message translates to:
  /// **'Raw headers'**
  String get chatMessageDetailsHeadersLabel;

  /// No description provided for @chatMessageDetailsHeadersActionLabel.
  ///
  /// In en, this message translates to:
  /// **'View headers'**
  String get chatMessageDetailsHeadersActionLabel;

  /// No description provided for @chatMessageDetailsHeadersNote.
  ///
  /// In en, this message translates to:
  /// **'Headers are loaded from the original RFC822 message.'**
  String get chatMessageDetailsHeadersNote;

  /// No description provided for @chatMessageDetailsHeadersLoadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Loading headers...'**
  String get chatMessageDetailsHeadersLoadingLabel;

  /// No description provided for @chatMessageDetailsHeadersUnavailableLabel.
  ///
  /// In en, this message translates to:
  /// **'Headers unavailable.'**
  String get chatMessageDetailsHeadersUnavailableLabel;

  /// No description provided for @chatMessageDetailsDebugDumpLabel.
  ///
  /// In en, this message translates to:
  /// **'Delta debug dump'**
  String get chatMessageDetailsDebugDumpLabel;

  /// No description provided for @chatMessageDetailsDebugDumpActionLabel.
  ///
  /// In en, this message translates to:
  /// **'View debug dump'**
  String get chatMessageDetailsDebugDumpActionLabel;

  /// No description provided for @chatMessageDetailsDebugDumpNote.
  ///
  /// In en, this message translates to:
  /// **'Shows Axichat-stored fields and Delta\'s parsed message payload. This is not the full raw MIME source.'**
  String get chatMessageDetailsDebugDumpNote;

  /// No description provided for @chatMessageDetailsDebugDumpLoadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Loading debug dump...'**
  String get chatMessageDetailsDebugDumpLoadingLabel;

  /// No description provided for @chatMessageDetailsDebugDumpUnavailableLabel.
  ///
  /// In en, this message translates to:
  /// **'Debug dump unavailable.'**
  String get chatMessageDetailsDebugDumpUnavailableLabel;

  /// No description provided for @chatMessageDetailsStanzaIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Stanza ID'**
  String get chatMessageDetailsStanzaIdLabel;

  /// No description provided for @chatMessageDetailsOriginIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Origin ID'**
  String get chatMessageDetailsOriginIdLabel;

  /// No description provided for @chatMessageDetailsOccupantIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Occupant ID'**
  String get chatMessageDetailsOccupantIdLabel;

  /// No description provided for @chatMessageDetailsDeltaAccountIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Delta account ID'**
  String get chatMessageDetailsDeltaAccountIdLabel;

  /// No description provided for @chatMessageDetailsDeltaIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Delta message ID'**
  String get chatMessageDetailsDeltaIdLabel;

  /// No description provided for @chatMessageDetailsLocalIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Local message ID'**
  String get chatMessageDetailsLocalIdLabel;

  /// No description provided for @chatCalendarFragmentShareDeniedMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar cards are disabled for your role in this room.'**
  String get chatCalendarFragmentShareDeniedMessage;

  /// No description provided for @chatAvailabilityRequestAccountMissingMessage.
  ///
  /// In en, this message translates to:
  /// **'Availability requests are unavailable right now.'**
  String get chatAvailabilityRequestAccountMissingMessage;

  /// No description provided for @chatAvailabilityRequestEmailUnsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'Availability is unavailable for email chats.'**
  String get chatAvailabilityRequestEmailUnsupportedMessage;

  /// No description provided for @chatAvailabilityRequestInvalidRangeMessage.
  ///
  /// In en, this message translates to:
  /// **'Availability request time is invalid.'**
  String get chatAvailabilityRequestInvalidRangeMessage;

  /// No description provided for @chatAvailabilityRequestCalendarUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Calendar is unavailable.'**
  String get chatAvailabilityRequestCalendarUnavailableMessage;

  /// No description provided for @chatAvailabilityRequestChatCalendarUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Chat calendar is unavailable.'**
  String get chatAvailabilityRequestChatCalendarUnavailableMessage;

  /// No description provided for @chatAvailabilityRequestTaskTitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Requested time'**
  String get chatAvailabilityRequestTaskTitleFallback;

  /// No description provided for @chatSenderAddressPrefix.
  ///
  /// In en, this message translates to:
  /// **'JID: '**
  String get chatSenderAddressPrefix;

  /// No description provided for @chatRecipientVisibilityCcLabel.
  ///
  /// In en, this message translates to:
  /// **'CC'**
  String get chatRecipientVisibilityCcLabel;

  /// No description provided for @chatEmailDeliveryInfoLabel.
  ///
  /// In en, this message translates to:
  /// **'Email delivery'**
  String get chatEmailDeliveryInfoLabel;

  /// No description provided for @chatInviteRoomFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'group chat'**
  String get chatInviteRoomFallbackLabel;

  /// No description provided for @chatInviteBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'You have been invited to a group chat'**
  String get chatInviteBodyLabel;

  /// No description provided for @chatInviteRevokedLabel.
  ///
  /// In en, this message translates to:
  /// **'Invite revoked'**
  String get chatInviteRevokedLabel;

  /// No description provided for @chatInviteAcceptedLabel.
  ///
  /// In en, this message translates to:
  /// **'Invite accepted'**
  String get chatInviteAcceptedLabel;

  /// No description provided for @chatInviteActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Join \'{roomName}\''**
  String chatInviteActionLabel(String roomName);

  /// No description provided for @chatInviteActionFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get chatInviteActionFallbackLabel;

  /// No description provided for @chatInviteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Accept invite?'**
  String get chatInviteConfirmTitle;

  /// No description provided for @chatInviteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Join \'{roomName}\'?'**
  String chatInviteConfirmMessage(String roomName);

  /// No description provided for @chatInviteConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get chatInviteConfirmLabel;

  /// No description provided for @chatChooseTextToAddHint.
  ///
  /// In en, this message translates to:
  /// **'Select a portion of the message to send to the calendar or edit it first.'**
  String get chatChooseTextToAddHint;

  /// No description provided for @chatAttachmentAutoDownloadLabel.
  ///
  /// In en, this message translates to:
  /// **'Automatically download attachments'**
  String get chatAttachmentAutoDownloadLabel;

  /// No description provided for @chatAttachmentAutoDownloadHintOn.
  ///
  /// In en, this message translates to:
  /// **'Attachments in this chat will download automatically.'**
  String get chatAttachmentAutoDownloadHintOn;

  /// No description provided for @chatAttachmentAutoDownloadHintOff.
  ///
  /// In en, this message translates to:
  /// **'Attachments are blocked until you approve them.'**
  String get chatAttachmentAutoDownloadHintOff;

  /// No description provided for @chatAttachmentCaption.
  ///
  /// In en, this message translates to:
  /// **'📎 {filename} ({size})'**
  String chatAttachmentCaption(String filename, String size);

  /// No description provided for @chatAttachmentFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get chatAttachmentFallbackLabel;

  /// No description provided for @commonFileSizeUnitBytes.
  ///
  /// In en, this message translates to:
  /// **'B'**
  String get commonFileSizeUnitBytes;

  /// No description provided for @commonFileSizeUnitKilobytes.
  ///
  /// In en, this message translates to:
  /// **'KB'**
  String get commonFileSizeUnitKilobytes;

  /// No description provided for @commonFileSizeUnitMegabytes.
  ///
  /// In en, this message translates to:
  /// **'MB'**
  String get commonFileSizeUnitMegabytes;

  /// No description provided for @commonFileSizeUnitGigabytes.
  ///
  /// In en, this message translates to:
  /// **'GB'**
  String get commonFileSizeUnitGigabytes;

  /// No description provided for @commonFileSizeUnitTerabytes.
  ///
  /// In en, this message translates to:
  /// **'TB'**
  String get commonFileSizeUnitTerabytes;

  /// No description provided for @chatAttachmentTooLargeMessageDefault.
  ///
  /// In en, this message translates to:
  /// **'Attachment exceeds the server limit.'**
  String get chatAttachmentTooLargeMessageDefault;

  /// No description provided for @chatAttachmentTooLargeMessage.
  ///
  /// In en, this message translates to:
  /// **'Attachment exceeds the server limit ({limit}).'**
  String chatAttachmentTooLargeMessage(String limit);

  /// No description provided for @chatMessageErrorWithBody.
  ///
  /// In en, this message translates to:
  /// **'{label}: \"{body}\"'**
  String chatMessageErrorWithBody(String label, String body);

  /// Label for the unread messages divider in chat history.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get chatUnreadDividerLabel;

  /// Neutral system row shown when Delta reports an email chat has become end-to-end encrypted.
  ///
  /// In en, this message translates to:
  /// **'Emails are end-to-end encrypted.'**
  String get chatEmailEncryptionStatusLabel;

  /// No description provided for @messageErrorServiceUnavailableTooltip.
  ///
  /// In en, this message translates to:
  /// **'The service reported a temporary issue.'**
  String get messageErrorServiceUnavailableTooltip;

  /// No description provided for @messageErrorServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Service unavailable'**
  String get messageErrorServiceUnavailable;

  /// No description provided for @messageErrorServerNotFound.
  ///
  /// In en, this message translates to:
  /// **'Server not found'**
  String get messageErrorServerNotFound;

  /// No description provided for @messageErrorServerTimeout.
  ///
  /// In en, this message translates to:
  /// **'Server timed out'**
  String get messageErrorServerTimeout;

  /// No description provided for @messageErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get messageErrorUnknown;

  /// No description provided for @messageErrorNotEncryptedForDevice.
  ///
  /// In en, this message translates to:
  /// **'Not encrypted for this device'**
  String get messageErrorNotEncryptedForDevice;

  /// No description provided for @messageErrorMalformedKey.
  ///
  /// In en, this message translates to:
  /// **'Malformed encryption key'**
  String get messageErrorMalformedKey;

  /// No description provided for @messageErrorUnknownSignedPrekey.
  ///
  /// In en, this message translates to:
  /// **'Unknown signed prekey'**
  String get messageErrorUnknownSignedPrekey;

  /// No description provided for @messageErrorNoDeviceSession.
  ///
  /// In en, this message translates to:
  /// **'No device session'**
  String get messageErrorNoDeviceSession;

  /// No description provided for @messageErrorSkippingTooManyKeys.
  ///
  /// In en, this message translates to:
  /// **'Too many keys skipped'**
  String get messageErrorSkippingTooManyKeys;

  /// No description provided for @messageErrorInvalidHmac.
  ///
  /// In en, this message translates to:
  /// **'Invalid HMAC'**
  String get messageErrorInvalidHmac;

  /// No description provided for @messageErrorMalformedCiphertext.
  ///
  /// In en, this message translates to:
  /// **'Malformed ciphertext'**
  String get messageErrorMalformedCiphertext;

  /// No description provided for @messageErrorNoKeyMaterial.
  ///
  /// In en, this message translates to:
  /// **'Missing key material'**
  String get messageErrorNoKeyMaterial;

  /// No description provided for @messageErrorNoDecryptionKey.
  ///
  /// In en, this message translates to:
  /// **'Missing decryption key'**
  String get messageErrorNoDecryptionKey;

  /// No description provided for @messageErrorInvalidKex.
  ///
  /// In en, this message translates to:
  /// **'Invalid key exchange'**
  String get messageErrorInvalidKex;

  /// No description provided for @messageErrorUnknownOmemo.
  ///
  /// In en, this message translates to:
  /// **'Unknown OMEMO error'**
  String get messageErrorUnknownOmemo;

  /// No description provided for @messageErrorInvalidAffixElements.
  ///
  /// In en, this message translates to:
  /// **'Invalid affix elements'**
  String get messageErrorInvalidAffixElements;

  /// No description provided for @messageErrorEmptyDeviceList.
  ///
  /// In en, this message translates to:
  /// **'Empty device list'**
  String get messageErrorEmptyDeviceList;

  /// No description provided for @messageErrorOmemoUnsupported.
  ///
  /// In en, this message translates to:
  /// **'OMEMO not supported'**
  String get messageErrorOmemoUnsupported;

  /// No description provided for @messageErrorEncryptionFailure.
  ///
  /// In en, this message translates to:
  /// **'Encryption failed'**
  String get messageErrorEncryptionFailure;

  /// No description provided for @messageErrorInvalidEnvelope.
  ///
  /// In en, this message translates to:
  /// **'Invalid envelope'**
  String get messageErrorInvalidEnvelope;

  /// No description provided for @messageErrorFileDownloadFailure.
  ///
  /// In en, this message translates to:
  /// **'File download failed'**
  String get messageErrorFileDownloadFailure;

  /// No description provided for @messageErrorFileUploadFailure.
  ///
  /// In en, this message translates to:
  /// **'File upload failed'**
  String get messageErrorFileUploadFailure;

  /// No description provided for @messageErrorFileDecryptionFailure.
  ///
  /// In en, this message translates to:
  /// **'File decryption failed'**
  String get messageErrorFileDecryptionFailure;

  /// No description provided for @messageErrorFileEncryptionFailure.
  ///
  /// In en, this message translates to:
  /// **'File encryption failed'**
  String get messageErrorFileEncryptionFailure;

  /// No description provided for @messageErrorPlaintextFileInOmemo.
  ///
  /// In en, this message translates to:
  /// **'Plaintext file in OMEMO message'**
  String get messageErrorPlaintextFileInOmemo;

  /// No description provided for @chatEmailDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Email failed'**
  String get chatEmailDeliveryFailed;

  /// No description provided for @chatXmppDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'XMPP failed'**
  String get chatXmppDeliveryFailed;

  /// No description provided for @chatDeliveryKnownXmpp.
  ///
  /// In en, this message translates to:
  /// **'This contact uses XMPP. Try sending that way.'**
  String get chatDeliveryKnownXmpp;

  /// No description provided for @chatDeliveryTryXmpp.
  ///
  /// In en, this message translates to:
  /// **'If this contact uses XMPP, try sending that way.'**
  String get chatDeliveryTryXmpp;

  /// No description provided for @chatDeliveryKnownEmail.
  ///
  /// In en, this message translates to:
  /// **'This contact uses email. Try sending that way.'**
  String get chatDeliveryKnownEmail;

  /// No description provided for @chatDeliveryTryEmail.
  ///
  /// In en, this message translates to:
  /// **'If this contact accepts email at this address, try sending an email.'**
  String get chatDeliveryTryEmail;

  /// No description provided for @messageErrorEmailSendFailure.
  ///
  /// In en, this message translates to:
  /// **'Email send failed'**
  String get messageErrorEmailSendFailure;

  /// No description provided for @messageErrorEmailAttachmentTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Email attachment too large'**
  String get messageErrorEmailAttachmentTooLarge;

  /// No description provided for @messageErrorEmailRecipientRejected.
  ///
  /// In en, this message translates to:
  /// **'Email recipient rejected'**
  String get messageErrorEmailRecipientRejected;

  /// No description provided for @messageErrorEmailAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Email authentication failed'**
  String get messageErrorEmailAuthenticationFailed;

  /// No description provided for @messageErrorEmailBounced.
  ///
  /// In en, this message translates to:
  /// **'Email bounced'**
  String get messageErrorEmailBounced;

  /// No description provided for @messageErrorEmailThrottled.
  ///
  /// In en, this message translates to:
  /// **'Email throttled'**
  String get messageErrorEmailThrottled;

  /// No description provided for @messageErrorNotDelivered.
  ///
  /// In en, this message translates to:
  /// **'Not delivered'**
  String get messageErrorNotDelivered;

  /// No description provided for @messageErrorOmemoOwnDeviceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Axichat could not publish this device\'s encryption keys. Reconnect and try again.'**
  String get messageErrorOmemoOwnDeviceUnavailable;

  /// No description provided for @messageErrorOmemoRecipientUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No usable encryption devices are published for this recipient. They may need to open an OMEMO-capable client.'**
  String get messageErrorOmemoRecipientUnavailable;

  /// No description provided for @messageErrorOmemoRecipientKeyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The recipient\'s encryption keys could not be retrieved. Try again shortly.'**
  String get messageErrorOmemoRecipientKeyUnavailable;

  /// No description provided for @messageErrorOmemoUntrustedDevice.
  ///
  /// In en, this message translates to:
  /// **'The recipient has an untrusted encryption device.'**
  String get messageErrorOmemoUntrustedDevice;

  /// No description provided for @messageErrorOmemoCompromisedDevice.
  ///
  /// In en, this message translates to:
  /// **'The recipient has a device marked as compromised.'**
  String get messageErrorOmemoCompromisedDevice;

  /// No description provided for @chatEmailResendFailedDetails.
  ///
  /// In en, this message translates to:
  /// **'Unable to resend the email.'**
  String get chatEmailResendFailedDetails;

  /// No description provided for @authEnableXmppOrSmtp.
  ///
  /// In en, this message translates to:
  /// **'Enable XMPP or SMTP to continue.'**
  String get authEnableXmppOrSmtp;

  /// No description provided for @authUsernamePasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Enter both your username and password.'**
  String get authUsernamePasswordMismatch;

  /// No description provided for @authStoredCredentialsOutdated.
  ///
  /// In en, this message translates to:
  /// **'Stored credentials are outdated. Please log in manually.'**
  String get authStoredCredentialsOutdated;

  /// No description provided for @authMissingDatabaseSecrets.
  ///
  /// In en, this message translates to:
  /// **'Local database secrets are missing for this account. Axichat cannot open your existing chats. Restore the original install or reset local data to continue.'**
  String get authMissingDatabaseSecrets;

  /// No description provided for @authInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect username or password'**
  String get authInvalidCredentials;

  /// No description provided for @authGenericError.
  ///
  /// In en, this message translates to:
  /// **'Error. Please try again later.'**
  String get authGenericError;

  /// No description provided for @authConnectionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to connect. Check your internet connection and try again.'**
  String get authConnectionUnavailable;

  /// No description provided for @authStorageLocked.
  ///
  /// In en, this message translates to:
  /// **'Storage is locked by another Axichat instance. Close other windows or processes and try again.'**
  String get authStorageLocked;

  /// No description provided for @authCredentialStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Secure credential storage is unavailable. Relaunch Axichat to try again.'**
  String get authCredentialStorageUnavailable;

  /// No description provided for @authLoginCredentialsStorageFailed.
  ///
  /// In en, this message translates to:
  /// **'This device failed to store login credentials. Next time you open the app, you may have to sign in again.'**
  String get authLoginCredentialsStorageFailed;

  /// No description provided for @authEmailServerUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Unable to reach the email server. Please try again.'**
  String get authEmailServerUnreachable;

  /// No description provided for @authEmailSetupFailed.
  ///
  /// In en, this message translates to:
  /// **'Email setup failed. Please try again.'**
  String get authEmailSetupFailed;

  /// No description provided for @authEmailPasswordMissing.
  ///
  /// In en, this message translates to:
  /// **'Stored email password missing. Please log in manually.'**
  String get authEmailPasswordMissing;

  /// No description provided for @authEmailAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Email authentication failed. Please log in again.'**
  String get authEmailAuthFailed;

  /// No description provided for @signupContactAdmin.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong during registration. Please contact your server administrator.'**
  String get signupContactAdmin;

  /// No description provided for @signupFailedTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Failed to register, try again later.'**
  String get signupFailedTryAgain;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'New passwords do not match.'**
  String get authPasswordMismatch;

  /// No description provided for @authPasswordChangeEmailNotReady.
  ///
  /// In en, this message translates to:
  /// **'Connect email before changing your password.'**
  String get authPasswordChangeEmailNotReady;

  /// No description provided for @authPasswordChangeDisabled.
  ///
  /// In en, this message translates to:
  /// **'Password changes are disabled for this account.'**
  String get authPasswordChangeDisabled;

  /// No description provided for @authPasswordChangeRejected.
  ///
  /// In en, this message translates to:
  /// **'Current password is incorrect, or the new password does not meet server requirements.'**
  String get authPasswordChangeRejected;

  /// No description provided for @authPasswordChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to change password. Please try again later.'**
  String get authPasswordChangeFailed;

  /// No description provided for @authPasswordChangeSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully.'**
  String get authPasswordChangeSuccess;

  /// No description provided for @authPasswordChangeReconnectPending.
  ///
  /// In en, this message translates to:
  /// **'Password changed. Email is reconnecting in the background.'**
  String get authPasswordChangeReconnectPending;

  /// No description provided for @authPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password. Please try again.'**
  String get authPasswordIncorrect;

  /// No description provided for @authDeviceOnlyPasswordUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Device-managed password is unavailable on this device. Account recovery is not possible.'**
  String get authDeviceOnlyPasswordUnavailable;

  /// No description provided for @authAccountNotFound.
  ///
  /// In en, this message translates to:
  /// **'Account not found.'**
  String get authAccountNotFound;

  /// No description provided for @authAccountAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'Account already exists.'**
  String get authAccountAlreadyExists;

  /// No description provided for @authAccountDeletionDisabled.
  ///
  /// In en, this message translates to:
  /// **'Account deletion is disabled for this account.'**
  String get authAccountDeletionDisabled;

  /// No description provided for @authSelfHostedAccountDeletionNotice.
  ///
  /// In en, this message translates to:
  /// **'To delete this self-hosted account, contact your server administrator.'**
  String get authSelfHostedAccountDeletionNotice;

  /// No description provided for @authAccountDeletionFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to delete account. Please try again later.'**
  String get authAccountDeletionFailed;

  /// No description provided for @authDemoModeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start demo mode. Please try again.'**
  String get authDemoModeFailed;

  /// No description provided for @authLoginBackoff.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait {seconds} seconds before trying again.'**
  String authLoginBackoff(Object seconds);

  /// No description provided for @signupAvatarCropTitle.
  ///
  /// In en, this message translates to:
  /// **'Crop & focus'**
  String get signupAvatarCropTitle;

  /// No description provided for @signupAvatarCropHint.
  ///
  /// In en, this message translates to:
  /// **'Only the area inside the circle will appear in the final avatar.'**
  String get signupAvatarCropHint;

  /// No description provided for @xmppOperationPubSubBookmarksStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing bookmarks...'**
  String get xmppOperationPubSubBookmarksStart;

  /// No description provided for @xmppOperationPubSubBookmarksSuccess.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks synced'**
  String get xmppOperationPubSubBookmarksSuccess;

  /// No description provided for @xmppOperationPubSubBookmarksFailure.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks sync failed'**
  String get xmppOperationPubSubBookmarksFailure;

  /// No description provided for @xmppOperationPubSubConversationsStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing chats list...'**
  String get xmppOperationPubSubConversationsStart;

  /// No description provided for @xmppOperationPubSubConversationsSuccess.
  ///
  /// In en, this message translates to:
  /// **'Chats list synced'**
  String get xmppOperationPubSubConversationsSuccess;

  /// No description provided for @xmppOperationPubSubConversationsFailure.
  ///
  /// In en, this message translates to:
  /// **'Chats list sync failed'**
  String get xmppOperationPubSubConversationsFailure;

  /// No description provided for @xmppOperationPubSubDraftsStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing drafts...'**
  String get xmppOperationPubSubDraftsStart;

  /// No description provided for @xmppOperationPubSubDraftsSuccess.
  ///
  /// In en, this message translates to:
  /// **'Drafts synced'**
  String get xmppOperationPubSubDraftsSuccess;

  /// No description provided for @xmppOperationPubSubDraftsFailure.
  ///
  /// In en, this message translates to:
  /// **'Drafts sync failed'**
  String get xmppOperationPubSubDraftsFailure;

  /// No description provided for @xmppOperationDraftSaveStart.
  ///
  /// In en, this message translates to:
  /// **'Saving draft...'**
  String get xmppOperationDraftSaveStart;

  /// No description provided for @xmppOperationDraftSaveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Draft saved'**
  String get xmppOperationDraftSaveSuccess;

  /// No description provided for @xmppOperationDraftSaveFailure.
  ///
  /// In en, this message translates to:
  /// **'Draft save failed'**
  String get xmppOperationDraftSaveFailure;

  /// No description provided for @xmppOperationPubSubSpamStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing spam list...'**
  String get xmppOperationPubSubSpamStart;

  /// No description provided for @xmppOperationPubSubSpamSuccess.
  ///
  /// In en, this message translates to:
  /// **'Spam list synced'**
  String get xmppOperationPubSubSpamSuccess;

  /// No description provided for @xmppOperationPubSubSpamFailure.
  ///
  /// In en, this message translates to:
  /// **'Spam list sync failed'**
  String get xmppOperationPubSubSpamFailure;

  /// No description provided for @xmppOperationPubSubEmailBlocklistStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing email blocklist...'**
  String get xmppOperationPubSubEmailBlocklistStart;

  /// No description provided for @xmppOperationPubSubEmailBlocklistSuccess.
  ///
  /// In en, this message translates to:
  /// **'Email blocklist synced'**
  String get xmppOperationPubSubEmailBlocklistSuccess;

  /// No description provided for @xmppOperationPubSubEmailBlocklistFailure.
  ///
  /// In en, this message translates to:
  /// **'Email blocklist sync failed'**
  String get xmppOperationPubSubEmailBlocklistFailure;

  /// No description provided for @xmppOperationPubSubCalendarSnapshotStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing calendar...'**
  String get xmppOperationPubSubCalendarSnapshotStart;

  /// No description provided for @xmppOperationPubSubCalendarSnapshotSuccess.
  ///
  /// In en, this message translates to:
  /// **'Calendar synced'**
  String get xmppOperationPubSubCalendarSnapshotSuccess;

  /// No description provided for @xmppOperationPubSubCalendarSnapshotFailure.
  ///
  /// In en, this message translates to:
  /// **'Calendar sync failed'**
  String get xmppOperationPubSubCalendarSnapshotFailure;

  /// No description provided for @xmppOperationPubSubAvatarMetadataStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing avatar details...'**
  String get xmppOperationPubSubAvatarMetadataStart;

  /// No description provided for @xmppOperationPubSubAvatarMetadataSuccess.
  ///
  /// In en, this message translates to:
  /// **'Avatar details synced'**
  String get xmppOperationPubSubAvatarMetadataSuccess;

  /// No description provided for @xmppOperationPubSubAvatarMetadataFailure.
  ///
  /// In en, this message translates to:
  /// **'Avatar details sync failed'**
  String get xmppOperationPubSubAvatarMetadataFailure;

  /// No description provided for @xmppOperationPubSubFetchStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing account updates...'**
  String get xmppOperationPubSubFetchStart;

  /// No description provided for @xmppOperationPubSubFetchSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account updates synced'**
  String get xmppOperationPubSubFetchSuccess;

  /// No description provided for @xmppOperationPubSubFetchFailure.
  ///
  /// In en, this message translates to:
  /// **'Account updates sync failed'**
  String get xmppOperationPubSubFetchFailure;

  /// No description provided for @xmppOperationMamLoginStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing messages...'**
  String get xmppOperationMamLoginStart;

  /// No description provided for @xmppOperationMamLoginSuccess.
  ///
  /// In en, this message translates to:
  /// **'Messages synced'**
  String get xmppOperationMamLoginSuccess;

  /// No description provided for @xmppOperationMamLoginFailure.
  ///
  /// In en, this message translates to:
  /// **'Message sync failed'**
  String get xmppOperationMamLoginFailure;

  /// No description provided for @xmppOperationMamGlobalStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing full history...'**
  String get xmppOperationMamGlobalStart;

  /// No description provided for @xmppOperationMamGlobalSuccess.
  ///
  /// In en, this message translates to:
  /// **'History synced'**
  String get xmppOperationMamGlobalSuccess;

  /// No description provided for @xmppOperationMamGlobalFailure.
  ///
  /// In en, this message translates to:
  /// **'History sync failed'**
  String get xmppOperationMamGlobalFailure;

  /// No description provided for @xmppOperationMamMucStart.
  ///
  /// In en, this message translates to:
  /// **'Syncing room history...'**
  String get xmppOperationMamMucStart;

  /// No description provided for @xmppOperationMamMucSuccess.
  ///
  /// In en, this message translates to:
  /// **'Room history synced'**
  String get xmppOperationMamMucSuccess;

  /// No description provided for @xmppOperationMamMucFailure.
  ///
  /// In en, this message translates to:
  /// **'Room history sync failed'**
  String get xmppOperationMamMucFailure;

  /// No description provided for @xmppOperationMamFetchStart.
  ///
  /// In en, this message translates to:
  /// **'Fetching archived messages...'**
  String get xmppOperationMamFetchStart;

  /// No description provided for @xmppOperationMamFetchSuccess.
  ///
  /// In en, this message translates to:
  /// **'Archive fetched'**
  String get xmppOperationMamFetchSuccess;

  /// No description provided for @xmppOperationMamFetchFailure.
  ///
  /// In en, this message translates to:
  /// **'Archive fetch failed'**
  String get xmppOperationMamFetchFailure;

  /// No description provided for @xmppOperationMucCreateStart.
  ///
  /// In en, this message translates to:
  /// **'Creating room...'**
  String get xmppOperationMucCreateStart;

  /// No description provided for @xmppOperationMucCreateSuccess.
  ///
  /// In en, this message translates to:
  /// **'Room created'**
  String get xmppOperationMucCreateSuccess;

  /// No description provided for @xmppOperationMucCreateFailure.
  ///
  /// In en, this message translates to:
  /// **'Room creation failed'**
  String get xmppOperationMucCreateFailure;

  /// No description provided for @xmppOperationMucJoinStart.
  ///
  /// In en, this message translates to:
  /// **'Joining room...'**
  String get xmppOperationMucJoinStart;

  /// No description provided for @xmppOperationMucJoinSuccess.
  ///
  /// In en, this message translates to:
  /// **'Room joined'**
  String get xmppOperationMucJoinSuccess;

  /// No description provided for @xmppOperationMucJoinFailure.
  ///
  /// In en, this message translates to:
  /// **'Room join failed'**
  String get xmppOperationMucJoinFailure;

  /// No description provided for @xmppOperationMucAvatarUpdateStart.
  ///
  /// In en, this message translates to:
  /// **'Updating room avatar...'**
  String get xmppOperationMucAvatarUpdateStart;

  /// No description provided for @xmppOperationMucAvatarUpdateSuccess.
  ///
  /// In en, this message translates to:
  /// **'Room avatar updated'**
  String get xmppOperationMucAvatarUpdateSuccess;

  /// No description provided for @xmppOperationMucAvatarUpdateFailure.
  ///
  /// In en, this message translates to:
  /// **'Room avatar update failed'**
  String get xmppOperationMucAvatarUpdateFailure;

  /// No description provided for @xmppOperationSelfAvatarPublishStart.
  ///
  /// In en, this message translates to:
  /// **'Publishing avatar...'**
  String get xmppOperationSelfAvatarPublishStart;

  /// No description provided for @xmppOperationSelfAvatarPublishSuccess.
  ///
  /// In en, this message translates to:
  /// **'Avatar published'**
  String get xmppOperationSelfAvatarPublishSuccess;

  /// No description provided for @xmppOperationSelfAvatarPublishFailure.
  ///
  /// In en, this message translates to:
  /// **'Avatar publish failed'**
  String get xmppOperationSelfAvatarPublishFailure;

  /// No description provided for @xmppOperationOmemoInitializationStart.
  ///
  /// In en, this message translates to:
  /// **'Preparing encryption...'**
  String get xmppOperationOmemoInitializationStart;

  /// No description provided for @xmppOperationOmemoInitializationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encryption ready'**
  String get xmppOperationOmemoInitializationSuccess;

  /// No description provided for @xmppOperationOmemoInitializationFailure.
  ///
  /// In en, this message translates to:
  /// **'Encryption setup failed'**
  String get xmppOperationOmemoInitializationFailure;

  /// No description provided for @xmppOperationOmemoDeviceMaintenanceStart.
  ///
  /// In en, this message translates to:
  /// **'Updating encryption device...'**
  String get xmppOperationOmemoDeviceMaintenanceStart;

  /// No description provided for @xmppOperationOmemoDeviceMaintenanceSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encryption device updated'**
  String get xmppOperationOmemoDeviceMaintenanceSuccess;

  /// No description provided for @xmppOperationOmemoDeviceMaintenanceFailure.
  ///
  /// In en, this message translates to:
  /// **'Encryption device update failed'**
  String get xmppOperationOmemoDeviceMaintenanceFailure;

  /// No description provided for @xmppOperationOmemoDeviceRefreshStart.
  ///
  /// In en, this message translates to:
  /// **'Refreshing encryption devices...'**
  String get xmppOperationOmemoDeviceRefreshStart;

  /// No description provided for @xmppOperationOmemoDeviceRefreshSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encryption devices refreshed'**
  String get xmppOperationOmemoDeviceRefreshSuccess;

  /// No description provided for @xmppOperationOmemoDeviceRefreshFailure.
  ///
  /// In en, this message translates to:
  /// **'Encryption device refresh failed'**
  String get xmppOperationOmemoDeviceRefreshFailure;

  /// No description provided for @xmppOperationOmemoSessionStart.
  ///
  /// In en, this message translates to:
  /// **'Preparing secure session...'**
  String get xmppOperationOmemoSessionStart;

  /// No description provided for @xmppOperationOmemoSessionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Secure session ready'**
  String get xmppOperationOmemoSessionSuccess;

  /// No description provided for @xmppOperationOmemoSessionFailure.
  ///
  /// In en, this message translates to:
  /// **'Secure session setup failed'**
  String get xmppOperationOmemoSessionFailure;

  /// No description provided for @xmppOperationProgressSummary.
  ///
  /// In en, this message translates to:
  /// **'{label} ({succeeded}/{total})'**
  String xmppOperationProgressSummary(String label, int succeeded, int total);

  /// No description provided for @xmppOperationOmemoPreKeyRotationStart.
  ///
  /// In en, this message translates to:
  /// **'Rotating encryption pre-keys...'**
  String get xmppOperationOmemoPreKeyRotationStart;

  /// No description provided for @xmppOperationOmemoPreKeyRotationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encryption pre-keys rotated'**
  String get xmppOperationOmemoPreKeyRotationSuccess;

  /// No description provided for @xmppOperationOmemoPreKeyRotationFailure.
  ///
  /// In en, this message translates to:
  /// **'Encryption pre-key rotation failed'**
  String get xmppOperationOmemoPreKeyRotationFailure;

  /// No description provided for @chatCapabilityReadReceipts.
  ///
  /// In en, this message translates to:
  /// **'Read receipts'**
  String get chatCapabilityReadReceipts;

  /// No description provided for @chatCapabilityTypingIndicators.
  ///
  /// In en, this message translates to:
  /// **'Typing indicators'**
  String get chatCapabilityTypingIndicators;

  /// No description provided for @chatCapabilityMessageHistory.
  ///
  /// In en, this message translates to:
  /// **'Message history'**
  String get chatCapabilityMessageHistory;

  /// No description provided for @chatCapabilityGroupChat.
  ///
  /// In en, this message translates to:
  /// **'Group chat'**
  String get chatCapabilityGroupChat;

  /// No description provided for @chatSettingsCapabilitiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Capabilities'**
  String get chatSettingsCapabilitiesTitle;

  /// No description provided for @chatSettingsCapabilitiesUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last checked: {timestamp}'**
  String chatSettingsCapabilitiesUpdated(Object timestamp);

  /// No description provided for @chatSettingsCapabilitiesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No features reported'**
  String get chatSettingsCapabilitiesEmpty;

  /// No description provided for @commonChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get commonChange;

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @authForgotUsernameOrPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot username or password?'**
  String get authForgotUsernameOrPassword;

  /// No description provided for @authAccountRepairRequired.
  ///
  /// In en, this message translates to:
  /// **'Account repair is required. Contact support or your server administrator.'**
  String get authAccountRepairRequired;

  /// No description provided for @authIdempotencyConflict.
  ///
  /// In en, this message translates to:
  /// **'This request no longer matches the previous attempt. Check the form and try again.'**
  String get authIdempotencyConflict;

  /// No description provided for @authRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again later.'**
  String get authRateLimited;

  /// No description provided for @signupAxiImUnavailableDescription.
  ///
  /// In en, this message translates to:
  /// **'Axichat is currently under the radar, so axi.im accounts can\'t be created in the app.'**
  String get signupAxiImUnavailableDescription;

  /// No description provided for @recoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Account recovery'**
  String get recoveryTitle;

  /// No description provided for @recoverySettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Account recovery'**
  String get recoverySettingsTitle;

  /// No description provided for @recoverySettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Review or change the recovery methods for this axi.im account.'**
  String get recoverySettingsDescription;

  /// No description provided for @recoverySettingsPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to manage account recovery.'**
  String get recoverySettingsPasswordDescription;

  /// No description provided for @recoveryWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up account recovery'**
  String get recoveryWelcomeTitle;

  /// No description provided for @recoveryWelcomeDescription.
  ///
  /// In en, this message translates to:
  /// **'Add a recovery email or authenticator app for password resets.'**
  String get recoveryWelcomeDescription;

  /// No description provided for @recoveryAddEmailAction.
  ///
  /// In en, this message translates to:
  /// **'Add recovery email'**
  String get recoveryAddEmailAction;

  /// No description provided for @recoveryAddTotpAction.
  ///
  /// In en, this message translates to:
  /// **'Add authenticator app'**
  String get recoveryAddTotpAction;

  /// No description provided for @recoverySkipForNow.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get recoverySkipForNow;

  /// No description provided for @recoveryChooseMethod.
  ///
  /// In en, this message translates to:
  /// **'Choose recovery method'**
  String get recoveryChooseMethod;

  /// No description provided for @recoveryEmailCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Email code'**
  String get recoveryEmailCodeAction;

  /// No description provided for @recoveryAuthenticatorCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Authenticator code'**
  String get recoveryAuthenticatorCodeAction;

  /// No description provided for @recoveryUsernamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Username or axi.im address'**
  String get recoveryUsernamePlaceholder;

  /// No description provided for @recoveryAxiAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an axi.im account.'**
  String get recoveryAxiAccountRequired;

  /// No description provided for @recoveryEmailPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Recovery email'**
  String get recoveryEmailPlaceholder;

  /// No description provided for @recoveryEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a recovery email.'**
  String get recoveryEmailRequired;

  /// No description provided for @recoveryCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'{length}-digit code'**
  String recoveryCodeLabel(int length);

  /// No description provided for @recoveryCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the code.'**
  String get recoveryCodeRequired;

  /// No description provided for @recoveryCodeIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get recoveryCodeIncomplete;

  /// No description provided for @recoveryNeutralEmailSent.
  ///
  /// In en, this message translates to:
  /// **'If the account and recovery email match, a code was sent. Check your inbox and spam folder.'**
  String get recoveryNeutralEmailSent;

  /// No description provided for @recoveryAuthenticatorCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the code from your authenticator app.'**
  String get recoveryAuthenticatorCodeHint;

  /// No description provided for @recoveryNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password for this account.'**
  String get recoveryNewPasswordHint;

  /// No description provided for @recoveryPasswordResetComplete.
  ///
  /// In en, this message translates to:
  /// **'Password reset complete. You can log in with the new password.'**
  String get recoveryPasswordResetComplete;

  /// No description provided for @recoveryRestartRequired.
  ///
  /// In en, this message translates to:
  /// **'Restart account recovery and try again.'**
  String get recoveryRestartRequired;

  /// No description provided for @recoveryInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'The code is not valid.'**
  String get recoveryInvalidCode;

  /// No description provided for @recoveryChallengeExpired.
  ///
  /// In en, this message translates to:
  /// **'That code expired. Restart this step.'**
  String get recoveryChallengeExpired;

  /// No description provided for @recoveryChallengeFailed.
  ///
  /// In en, this message translates to:
  /// **'Too many incorrect codes. Restart this step.'**
  String get recoveryChallengeFailed;

  /// No description provided for @recoveryNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Account recovery is not configured for this account.'**
  String get recoveryNotConfigured;

  /// No description provided for @recoveryGenericError.
  ///
  /// In en, this message translates to:
  /// **'Account recovery failed. Try again.'**
  String get recoveryGenericError;

  /// No description provided for @recoveryEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Recovery email'**
  String get recoveryEmailTitle;

  /// No description provided for @recoveryTotpTitle.
  ///
  /// In en, this message translates to:
  /// **'Authenticator app'**
  String get recoveryTotpTitle;

  /// No description provided for @recoveryEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get recoveryEnabled;

  /// No description provided for @recoveryNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get recoveryNotSet;

  /// No description provided for @recoveryEmailSetupCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the code sent to your recovery email. If you don’t see the email, check your spam folder.'**
  String get recoveryEmailSetupCodeHint;

  /// No description provided for @recoveryTotpSetupHint.
  ///
  /// In en, this message translates to:
  /// **'Add this secret to your authenticator app, then enter the 6-digit code.'**
  String get recoveryTotpSetupHint;

  /// No description provided for @recoveryTotpSetupStartHint.
  ///
  /// In en, this message translates to:
  /// **'Generate an authenticator secret for this account, then enter the 6-digit code from your app.'**
  String get recoveryTotpSetupStartHint;

  /// No description provided for @recoveryCreateNewTotpAction.
  ///
  /// In en, this message translates to:
  /// **'Create new'**
  String get recoveryCreateNewTotpAction;

  /// No description provided for @recoveryRemoveEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove recovery email'**
  String get recoveryRemoveEmailTitle;

  /// No description provided for @recoveryRemoveTotpTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove authenticator app'**
  String get recoveryRemoveTotpTitle;

  /// No description provided for @recoveryRemoveConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove this recovery method?'**
  String get recoveryRemoveConfirmMessage;

  /// No description provided for @calendarSyncedReminderNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Reminder alerts disabled'**
  String get calendarSyncedReminderNoticeTitle;

  /// No description provided for @calendarSyncedReminderNoticeMessage.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications to receive reminders.'**
  String get calendarSyncedReminderNoticeMessage;

  /// No description provided for @calendarReminderAlarmPermissionMessage.
  ///
  /// In en, this message translates to:
  /// **'Allow “Alarms & reminders” for alerts when Axichat is closed.'**
  String get calendarReminderAlarmPermissionMessage;

  /// No description provided for @calendarSyncedReminderEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get calendarSyncedReminderEnableAction;

  /// No description provided for @calendarReminderLimitedTitle.
  ///
  /// In en, this message translates to:
  /// **'Reminder alerts limited'**
  String get calendarReminderLimitedTitle;

  /// No description provided for @calendarReminderCapacityMessage.
  ///
  /// In en, this message translates to:
  /// **'Some alerts don’t fit on this device. Open Axichat regularly to schedule more as space becomes available.'**
  String get calendarReminderCapacityMessage;

  /// No description provided for @calendarReminderAppOnlyMessage.
  ///
  /// In en, this message translates to:
  /// **'Keep Axichat running to receive reminders on this device.'**
  String get calendarReminderAppOnlyMessage;

  /// No description provided for @calendarReminderAppOnlyCapacityMessage.
  ///
  /// In en, this message translates to:
  /// **'Some alerts are waiting for space. Keep Axichat running to receive reminders and schedule the next ones.'**
  String get calendarReminderAppOnlyCapacityMessage;

  /// No description provided for @calendarReminderUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'This device couldn’t schedule some reminders. Reopen Axichat to try again.'**
  String get calendarReminderUnavailableMessage;

  /// No description provided for @calendarReminderBeforeStartLabel.
  ///
  /// In en, this message translates to:
  /// **'Before start'**
  String get calendarReminderBeforeStartLabel;

  /// No description provided for @calendarReminderBeforeDeadlineLabel.
  ///
  /// In en, this message translates to:
  /// **'Before deadline'**
  String get calendarReminderBeforeDeadlineLabel;

  /// No description provided for @calendarReminderAtStartLabel.
  ///
  /// In en, this message translates to:
  /// **'At start'**
  String get calendarReminderAtStartLabel;

  /// No description provided for @calendarReminderAtDeadlineLabel.
  ///
  /// In en, this message translates to:
  /// **'At deadline'**
  String get calendarReminderAtDeadlineLabel;

  /// No description provided for @calendarReminderAdvancedAlarms.
  ///
  /// In en, this message translates to:
  /// **'Advanced alarms'**
  String get calendarReminderAdvancedAlarms;

  /// No description provided for @calendarReminderAdvancedAlarmsActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get calendarReminderAdvancedAlarmsActive;

  /// No description provided for @calendarReminderAdvancedAlarmsApplied.
  ///
  /// In en, this message translates to:
  /// **'Advanced alarms applied'**
  String get calendarReminderAdvancedAlarmsApplied;

  /// No description provided for @calendarReminderNotificationsRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Reminders need notifications'**
  String get calendarReminderNotificationsRequiredTitle;

  /// No description provided for @calendarReminderNotificationsRequiredMessage.
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications to add reminders on this device.'**
  String get calendarReminderNotificationsRequiredMessage;

  /// No description provided for @calendarReminderOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get calendarReminderOpenSettings;

  /// No description provided for @calendarReminderMixedLabel.
  ///
  /// In en, this message translates to:
  /// **'Mixed'**
  String get calendarReminderMixedLabel;

  /// No description provided for @calendarLinkGeoSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Link & geo'**
  String get calendarLinkGeoSectionTitle;

  /// No description provided for @calendarLinkHint.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get calendarLinkHint;

  /// No description provided for @calendarLatitudeHint.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get calendarLatitudeHint;

  /// No description provided for @calendarLongitudeHint.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get calendarLongitudeHint;

  /// No description provided for @calendarAvailabilityCardShareLabel.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get calendarAvailabilityCardShareLabel;

  /// No description provided for @calendarAvailabilityCardShareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap to view free/busy.'**
  String get calendarAvailabilityCardShareSubtitle;

  /// No description provided for @calendarAvailabilityViewerSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Compare with'**
  String get calendarAvailabilityViewerSourceLabel;

  /// No description provided for @calendarAvailabilityViewerPersonalLabel.
  ///
  /// In en, this message translates to:
  /// **'Personal calendar'**
  String get calendarAvailabilityViewerPersonalLabel;

  /// No description provided for @calendarAvailabilityViewerChatLabel.
  ///
  /// In en, this message translates to:
  /// **'Chat calendar'**
  String get calendarAvailabilityViewerChatLabel;

  /// No description provided for @calendarAvailabilityViewerChatLabelFor.
  ///
  /// In en, this message translates to:
  /// **'Chat calendar: {label}'**
  String calendarAvailabilityViewerChatLabelFor(String label);

  /// No description provided for @calendarAvailabilityViewerMutualHint.
  ///
  /// In en, this message translates to:
  /// **'Tap mutual time to request.'**
  String get calendarAvailabilityViewerMutualHint;

  /// No description provided for @calendarAvailabilityViewerTitleFallback.
  ///
  /// In en, this message translates to:
  /// **'Free/busy'**
  String get calendarAvailabilityViewerTitleFallback;

  /// No description provided for @calendarAvailabilityViewerOwnerTitle.
  ///
  /// In en, this message translates to:
  /// **'Free/busy for {owner}'**
  String calendarAvailabilityViewerOwnerTitle(String owner);

  /// No description provided for @calendarAvailabilityViewerBusyFor.
  ///
  /// In en, this message translates to:
  /// **'Busy: {owner}'**
  String calendarAvailabilityViewerBusyFor(String owner);

  /// No description provided for @calendarAvailabilityViewerMutualLabel.
  ///
  /// In en, this message translates to:
  /// **'Mutual'**
  String get calendarAvailabilityViewerMutualLabel;

  /// No description provided for @commonDurationWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} week} other {{count} weeks}}'**
  String commonDurationWeeks(int count);

  /// No description provided for @commonDurationDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} day} other {{count} days}}'**
  String commonDurationDays(int count);

  /// No description provided for @calendarCategoriesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get calendarCategoriesSectionTitle;

  /// No description provided for @calendarCategoriesHint.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get calendarCategoriesHint;

  /// No description provided for @calendarAttachmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get calendarAttachmentsTitle;

  /// No description provided for @calendarChecklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get calendarChecklistTitle;

  /// No description provided for @calendarParticipantRoleChair.
  ///
  /// In en, this message translates to:
  /// **'Chair'**
  String get calendarParticipantRoleChair;

  /// No description provided for @calendarParticipantRoleRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get calendarParticipantRoleRequired;

  /// No description provided for @calendarParticipantRoleOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get calendarParticipantRoleOptional;

  /// No description provided for @calendarParticipantRoleNonParticipant.
  ///
  /// In en, this message translates to:
  /// **'Non-participant'**
  String get calendarParticipantRoleNonParticipant;

  /// No description provided for @calendarParticipantStatusNeedsAction.
  ///
  /// In en, this message translates to:
  /// **'Needs action'**
  String get calendarParticipantStatusNeedsAction;

  /// No description provided for @calendarParticipantStatusAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get calendarParticipantStatusAccepted;

  /// No description provided for @calendarParticipantStatusDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get calendarParticipantStatusDeclined;

  /// No description provided for @calendarParticipantStatusTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get calendarParticipantStatusTentative;

  /// No description provided for @calendarParticipantStatusDelegated.
  ///
  /// In en, this message translates to:
  /// **'Delegated'**
  String get calendarParticipantStatusDelegated;

  /// No description provided for @calendarParticipantStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get calendarParticipantStatusCompleted;

  /// No description provided for @calendarParticipantStatusInProcess.
  ///
  /// In en, this message translates to:
  /// **'In process'**
  String get calendarParticipantStatusInProcess;

  /// No description provided for @calendarInvitationStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Invitation status'**
  String get calendarInvitationStatusTitle;

  /// No description provided for @calendarInvitationMethodLabel.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get calendarInvitationMethodLabel;

  /// No description provided for @calendarInvitationSequenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Sequence'**
  String get calendarInvitationSequenceLabel;

  /// No description provided for @calendarInvitationRequestStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Request status'**
  String get calendarInvitationRequestStatusLabel;

  /// No description provided for @meetingRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Meeting requests'**
  String get meetingRequestsTitle;

  /// No description provided for @meetingRequestsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No meeting requests'**
  String get meetingRequestsEmpty;

  /// No description provided for @meetingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Meetings'**
  String get meetingsTitle;

  /// No description provided for @meetingsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No meetings yet'**
  String get meetingsEmpty;

  /// No description provided for @meetingsNewAction.
  ///
  /// In en, this message translates to:
  /// **'New meeting'**
  String get meetingsNewAction;

  /// No description provided for @meetingsRequestsTab.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get meetingsRequestsTab;

  /// No description provided for @meetingsUpcomingTab.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get meetingsUpcomingTab;

  /// No description provided for @meetingsHistoryTab.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get meetingsHistoryTab;

  /// No description provided for @meetingsUpcomingEmpty.
  ///
  /// In en, this message translates to:
  /// **'No upcoming meetings'**
  String get meetingsUpcomingEmpty;

  /// No description provided for @meetingsHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No meeting history'**
  String get meetingsHistoryEmpty;

  /// No description provided for @meetingBasicsLabel.
  ///
  /// In en, this message translates to:
  /// **'Basics'**
  String get meetingBasicsLabel;

  /// No description provided for @meetingGuestsLabel.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get meetingGuestsLabel;

  /// No description provided for @meetingAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose an email account.'**
  String get meetingAccountRequired;

  /// No description provided for @meetingGuestsRequired.
  ///
  /// In en, this message translates to:
  /// **'Add at least one guest.'**
  String get meetingGuestsRequired;

  /// No description provided for @meetingTimeZoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid time zone.'**
  String get meetingTimeZoneInvalid;

  /// No description provided for @meetingDateRangeInvalid.
  ///
  /// In en, this message translates to:
  /// **'End must be after start.'**
  String get meetingDateRangeInvalid;

  /// No description provided for @meetingRemovedRecipientsHelp.
  ///
  /// In en, this message translates to:
  /// **'These guests will receive a cancellation when you send this update.'**
  String get meetingRemovedRecipientsHelp;

  /// No description provided for @meetingPeopleLabel.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get meetingPeopleLabel;

  /// No description provided for @meetingGuestRoleRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose Required or Optional for each guest under Guest roles.'**
  String get meetingGuestRoleRequired;

  /// No description provided for @meetingGuestRolesLabel.
  ///
  /// In en, this message translates to:
  /// **'Guest roles'**
  String get meetingGuestRolesLabel;

  /// No description provided for @meetingGuestAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Add any email address'**
  String get meetingGuestAddressHint;

  /// No description provided for @meetingRequestResponsesLabel.
  ///
  /// In en, this message translates to:
  /// **'Ask guests to respond'**
  String get meetingRequestResponsesLabel;

  /// No description provided for @meetingTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Meeting title'**
  String get meetingTitleHint;

  /// No description provided for @meetingUntitledTitle.
  ///
  /// In en, this message translates to:
  /// **'Untitled meeting'**
  String get meetingUntitledTitle;

  /// No description provided for @meetingAccountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This meeting’s email account is unavailable.'**
  String get meetingAccountUnavailable;

  /// No description provided for @meetingAllDayLabel.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get meetingAllDayLabel;

  /// No description provided for @calendarTimeZoneSetting.
  ///
  /// In en, this message translates to:
  /// **'Calendar time zone'**
  String get calendarTimeZoneSetting;

  /// No description provided for @calendarUseDeviceTimeZone.
  ///
  /// In en, this message translates to:
  /// **'Use device time zone'**
  String get calendarUseDeviceTimeZone;

  /// No description provided for @calendarTimeZoneInvalidSlot.
  ///
  /// In en, this message translates to:
  /// **'This time does not exist in the selected time zone.'**
  String get calendarTimeZoneInvalidSlot;

  /// No description provided for @meetingTimeZoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get meetingTimeZoneLabel;

  /// No description provided for @meetingTimeZoneSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search city or time zone'**
  String get meetingTimeZoneSearchHint;

  /// No description provided for @meetingLocationMissing.
  ///
  /// In en, this message translates to:
  /// **'No location added'**
  String get meetingLocationMissing;

  /// No description provided for @meetingOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Open meeting link'**
  String get meetingOpenLink;

  /// No description provided for @meetingLocationFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get meetingLocationFieldLabel;

  /// No description provided for @meetingUrlFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Meeting link'**
  String get meetingUrlFieldLabel;

  /// No description provided for @meetingDescriptionFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get meetingDescriptionFieldLabel;

  /// No description provided for @meetingTypeTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get meetingTypeTask;

  /// No description provided for @meetingTypeMeeting.
  ///
  /// In en, this message translates to:
  /// **'Meeting'**
  String get meetingTypeMeeting;

  /// No description provided for @meetingConvertAction.
  ///
  /// In en, this message translates to:
  /// **'Create meeting from this item'**
  String get meetingConvertAction;

  /// No description provided for @meetingScheduleAgain.
  ///
  /// In en, this message translates to:
  /// **'Schedule again'**
  String get meetingScheduleAgain;

  /// No description provided for @meetingScheduleAgainInvalid.
  ///
  /// In en, this message translates to:
  /// **'That time is unavailable on this date. Choose another date.'**
  String get meetingScheduleAgainInvalid;

  /// No description provided for @meetingEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit meeting'**
  String get meetingEditAction;

  /// No description provided for @meetingRelayWarning.
  ///
  /// In en, this message translates to:
  /// **'The email was relayed by a different sender. The RSVP identity came from the calendar reply.'**
  String get meetingRelayWarning;

  /// No description provided for @meetingExternalMailboxUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Meeting actions for {mailbox} are unavailable on this device.'**
  String meetingExternalMailboxUnavailable(String mailbox);

  /// No description provided for @meetingReplyAccepted.
  ///
  /// In en, this message translates to:
  /// **'{address} accepted'**
  String meetingReplyAccepted(String address);

  /// No description provided for @meetingReplyTentative.
  ///
  /// In en, this message translates to:
  /// **'{address} may attend'**
  String meetingReplyTentative(String address);

  /// No description provided for @meetingReplyDeclined.
  ///
  /// In en, this message translates to:
  /// **'{address} declined'**
  String meetingReplyDeclined(String address);

  /// No description provided for @meetingOrganizerLabel.
  ///
  /// In en, this message translates to:
  /// **'Organizer: {address}'**
  String meetingOrganizerLabel(String address);

  /// No description provided for @meetingLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Location: {location}'**
  String meetingLocationLabel(String location);

  /// No description provided for @meetingAcceptAction.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get meetingAcceptAction;

  /// No description provided for @meetingRespondAction.
  ///
  /// In en, this message translates to:
  /// **'Send response'**
  String get meetingRespondAction;

  /// No description provided for @meetingTentativeAction.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get meetingTentativeAction;

  /// No description provided for @meetingDeclineAction.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get meetingDeclineAction;

  /// No description provided for @meetingStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get meetingStatusDraft;

  /// No description provided for @meetingStatusScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get meetingStatusScheduled;

  /// No description provided for @meetingStatusPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get meetingStatusPast;

  /// No description provided for @meetingStatusNeedsAction.
  ///
  /// In en, this message translates to:
  /// **'Needs response'**
  String get meetingStatusNeedsAction;

  /// No description provided for @meetingStatusAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get meetingStatusAccepted;

  /// No description provided for @meetingStatusTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get meetingStatusTentative;

  /// No description provided for @meetingStatusDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get meetingStatusDeclined;

  /// No description provided for @meetingStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get meetingStatusCancelled;

  /// No description provided for @meetingStatusInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid invitation'**
  String get meetingStatusInvalid;

  /// No description provided for @meetingResponseSubject.
  ///
  /// In en, this message translates to:
  /// **'Re: {title}'**
  String meetingResponseSubject(String title);

  /// No description provided for @meetingResponseAcceptedBody.
  ///
  /// In en, this message translates to:
  /// **'Accepted: {title}'**
  String meetingResponseAcceptedBody(String title);

  /// No description provided for @meetingResponseTentativeBody.
  ///
  /// In en, this message translates to:
  /// **'Tentatively accepted: {title}'**
  String meetingResponseTentativeBody(String title);

  /// No description provided for @meetingResponseDeclinedBody.
  ///
  /// In en, this message translates to:
  /// **'Declined: {title}'**
  String meetingResponseDeclinedBody(String title);

  /// No description provided for @meetingSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Some meeting emails could not be sent. Check the recipients and try again.'**
  String get meetingSendFailed;

  /// No description provided for @meetingSubjectTooLong.
  ///
  /// In en, this message translates to:
  /// **'The meeting email subject must be {max} {unit} or less. Shorten the meeting title and try again.'**
  String meetingSubjectTooLong(int max, String unit);

  /// No description provided for @meetingInvitationTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The meeting invitation is too large (maximum {max} {unit}). Shorten its details and try again.'**
  String meetingInvitationTooLarge(int max, String unit);

  /// No description provided for @meetingInvitationUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This invitation cannot be processed safely.'**
  String get meetingInvitationUnsupported;

  /// No description provided for @meetingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This meeting is no longer available.'**
  String get meetingUnavailable;

  /// No description provided for @meetingViewOriginalEmail.
  ///
  /// In en, this message translates to:
  /// **'View original email'**
  String get meetingViewOriginalEmail;

  /// No description provided for @meetingOriginalEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Original email'**
  String get meetingOriginalEmailTitle;

  /// No description provided for @meetingViewInChat.
  ///
  /// In en, this message translates to:
  /// **'View in chat'**
  String get meetingViewInChat;

  /// No description provided for @meetingSourceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The original meeting message is unavailable.'**
  String get meetingSourceUnavailable;

  /// No description provided for @meetingEmailAwaitingSend.
  ///
  /// In en, this message translates to:
  /// **'Waiting for email send confirmation.'**
  String get meetingEmailAwaitingSend;

  /// No description provided for @meetingInvitationsUseEmail.
  ///
  /// In en, this message translates to:
  /// **'Invitations are sent by email.'**
  String get meetingInvitationsUseEmail;

  /// No description provided for @meetingSendInvitationAction.
  ///
  /// In en, this message translates to:
  /// **'Send invitation'**
  String get meetingSendInvitationAction;

  /// No description provided for @meetingRequestSubject.
  ///
  /// In en, this message translates to:
  /// **'Invitation: {title}'**
  String meetingRequestSubject(String title);

  /// No description provided for @meetingRequestComposerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send a meeting request by email.'**
  String get meetingRequestComposerSubtitle;

  /// No description provided for @meetingEmailActionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cancellation emails will be sent to the selected guests.'**
  String get meetingEmailActionSubtitle;

  /// No description provided for @meetingEmailMessageLabel.
  ///
  /// In en, this message translates to:
  /// **'Email message'**
  String get meetingEmailMessageLabel;

  /// No description provided for @meetingRemovedRecipientsLabel.
  ///
  /// In en, this message translates to:
  /// **'Removed guests'**
  String get meetingRemovedRecipientsLabel;

  /// No description provided for @meetingRequestSent.
  ///
  /// In en, this message translates to:
  /// **'Meeting email submitted for sending.'**
  String get meetingRequestSent;

  /// No description provided for @meetingDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Meeting details'**
  String get meetingDetailsTitle;

  /// No description provided for @meetingAttendeesLabel.
  ///
  /// In en, this message translates to:
  /// **'Attendees: {addresses}'**
  String meetingAttendeesLabel(String addresses);

  /// No description provided for @meetingSendUpdateAction.
  ///
  /// In en, this message translates to:
  /// **'Send update'**
  String get meetingSendUpdateAction;

  /// No description provided for @meetingCancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel meeting'**
  String get meetingCancelAction;

  /// No description provided for @meetingUpdateSubject.
  ///
  /// In en, this message translates to:
  /// **'Updated: {title}'**
  String meetingUpdateSubject(String title);

  /// No description provided for @meetingUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'Meeting updated: {title}'**
  String meetingUpdateBody(String title);

  /// No description provided for @meetingRescheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Reschedule meeting?'**
  String get meetingRescheduleTitle;

  /// No description provided for @meetingRescheduleMessage.
  ///
  /// In en, this message translates to:
  /// **'This will update {title} and email every guest shown below.'**
  String meetingRescheduleMessage(String title);

  /// No description provided for @meetingRescheduleCurrentTime.
  ///
  /// In en, this message translates to:
  /// **'Current time'**
  String get meetingRescheduleCurrentTime;

  /// No description provided for @meetingRescheduleNewTime.
  ///
  /// In en, this message translates to:
  /// **'New time'**
  String get meetingRescheduleNewTime;

  /// No description provided for @meetingRescheduleAction.
  ///
  /// In en, this message translates to:
  /// **'Reschedule'**
  String get meetingRescheduleAction;

  /// No description provided for @meetingCancelSubject.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {title}'**
  String meetingCancelSubject(String title);

  /// No description provided for @meetingCancelBody.
  ///
  /// In en, this message translates to:
  /// **'Meeting cancelled: {title}'**
  String meetingCancelBody(String title);

  /// No description provided for @meetingScheduleRequired.
  ///
  /// In en, this message translates to:
  /// **'Schedule the item before sending a meeting invitation.'**
  String get meetingScheduleRequired;

  /// No description provided for @calendarMethodPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get calendarMethodPublish;

  /// No description provided for @calendarMethodRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get calendarMethodRequest;

  /// No description provided for @calendarMethodReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get calendarMethodReply;

  /// No description provided for @calendarMethodCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get calendarMethodCancel;

  /// No description provided for @calendarMethodAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get calendarMethodAdd;

  /// No description provided for @calendarMethodRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get calendarMethodRefresh;

  /// No description provided for @calendarMethodCounter.
  ///
  /// In en, this message translates to:
  /// **'Counter'**
  String get calendarMethodCounter;

  /// No description provided for @calendarMethodDeclineCounter.
  ///
  /// In en, this message translates to:
  /// **'Decline counter'**
  String get calendarMethodDeclineCounter;

  /// No description provided for @calendarIcsDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'ICS diagnostics'**
  String get calendarIcsDiagnosticsTitle;

  /// No description provided for @calendarIcsDiagnosticsMetadataTitle.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get calendarIcsDiagnosticsMetadataTitle;

  /// No description provided for @calendarIcsDiagnosticsRawPropertiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Raw properties'**
  String get calendarIcsDiagnosticsRawPropertiesTitle;

  /// No description provided for @calendarIcsDiagnosticsRawComponentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Raw components'**
  String get calendarIcsDiagnosticsRawComponentsTitle;

  /// No description provided for @calendarIcsDiagnosticsNotSetLabel.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get calendarIcsDiagnosticsNotSetLabel;

  /// No description provided for @calendarIcsDiagnosticsParametersLabel.
  ///
  /// In en, this message translates to:
  /// **'Parameters'**
  String get calendarIcsDiagnosticsParametersLabel;

  /// No description provided for @calendarIcsDiagnosticsComponentPropertiesLabel.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get calendarIcsDiagnosticsComponentPropertiesLabel;

  /// No description provided for @calendarIcsDiagnosticsComponentChildrenLabel.
  ///
  /// In en, this message translates to:
  /// **'Subcomponents'**
  String get calendarIcsDiagnosticsComponentChildrenLabel;

  /// No description provided for @calendarIcsDiagnosticsPropertyFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Property'**
  String get calendarIcsDiagnosticsPropertyFallbackLabel;

  /// No description provided for @calendarIcsDiagnosticsComponentFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Component'**
  String get calendarIcsDiagnosticsComponentFallbackLabel;

  /// No description provided for @calendarIcsDiagnosticsParameterFallbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Parameter'**
  String get calendarIcsDiagnosticsParameterFallbackLabel;

  /// No description provided for @calendarIcsDiagnosticsPropertyCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} property} other {{count} properties}}'**
  String calendarIcsDiagnosticsPropertyCount(int count);

  /// No description provided for @calendarIcsDiagnosticsSubcomponentCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} subcomponent} other {{count} subcomponents}}'**
  String calendarIcsDiagnosticsSubcomponentCount(int count);

  /// No description provided for @calendarRecurrenceFrequencyNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get calendarRecurrenceFrequencyNever;

  /// No description provided for @calendarRecurrenceFrequencyDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get calendarRecurrenceFrequencyDaily;

  /// No description provided for @calendarRecurrenceFrequencyWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get calendarRecurrenceFrequencyWeekdays;

  /// No description provided for @calendarRecurrenceFrequencyWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get calendarRecurrenceFrequencyWeekly;

  /// No description provided for @calendarRecurrenceFrequencyMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get calendarRecurrenceFrequencyMonthly;

  /// No description provided for @calendarRecurrenceFrequencyYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get calendarRecurrenceFrequencyYearly;

  /// No description provided for @calendarRecurrenceIntervalDays.
  ///
  /// In en, this message translates to:
  /// **'day(s)'**
  String get calendarRecurrenceIntervalDays;

  /// No description provided for @calendarRecurrenceIntervalWeeks.
  ///
  /// In en, this message translates to:
  /// **'week(s)'**
  String get calendarRecurrenceIntervalWeeks;

  /// No description provided for @calendarRecurrenceIntervalMonths.
  ///
  /// In en, this message translates to:
  /// **'month(s)'**
  String get calendarRecurrenceIntervalMonths;

  /// No description provided for @calendarRecurrenceIntervalYears.
  ///
  /// In en, this message translates to:
  /// **'year(s)'**
  String get calendarRecurrenceIntervalYears;

  /// No description provided for @calendarRecurrenceIntervalTimes.
  ///
  /// In en, this message translates to:
  /// **'time(s)'**
  String get calendarRecurrenceIntervalTimes;

  /// No description provided for @calendarRecurrenceRepeatEveryLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat every'**
  String get calendarRecurrenceRepeatEveryLabel;

  /// No description provided for @calendarRecurrenceAdvancedRulesLabel.
  ///
  /// In en, this message translates to:
  /// **'Advanced rules'**
  String get calendarRecurrenceAdvancedRulesLabel;

  /// No description provided for @calendarRecurrenceAdvancedAppliedLabel.
  ///
  /// In en, this message translates to:
  /// **'Advanced rules applied'**
  String get calendarRecurrenceAdvancedAppliedLabel;

  /// No description provided for @calendarRecurrenceAdvancedActiveLabel.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get calendarRecurrenceAdvancedActiveLabel;

  /// No description provided for @calendarRecurrenceWeekdayRulesLabel.
  ///
  /// In en, this message translates to:
  /// **'Weekday rules'**
  String get calendarRecurrenceWeekdayRulesLabel;

  /// No description provided for @calendarRecurrenceWeekdayRulesHelper.
  ///
  /// In en, this message translates to:
  /// **'Add weekday rules like every Monday or 1st Friday.'**
  String get calendarRecurrenceWeekdayRulesHelper;

  /// No description provided for @calendarRecurrenceMonthsLabel.
  ///
  /// In en, this message translates to:
  /// **'Months'**
  String get calendarRecurrenceMonthsLabel;

  /// No description provided for @calendarRecurrenceMonthDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Month days'**
  String get calendarRecurrenceMonthDaysLabel;

  /// No description provided for @calendarRecurrenceMonthDaysHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1, 15, -1'**
  String get calendarRecurrenceMonthDaysHint;

  /// No description provided for @calendarRecurrenceYearDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Year days'**
  String get calendarRecurrenceYearDaysLabel;

  /// No description provided for @calendarRecurrenceYearDaysHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1, 120, -1'**
  String get calendarRecurrenceYearDaysHint;

  /// No description provided for @calendarRecurrenceWeekNumbersLabel.
  ///
  /// In en, this message translates to:
  /// **'Week numbers'**
  String get calendarRecurrenceWeekNumbersLabel;

  /// No description provided for @calendarRecurrenceWeekNumbersHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1, 20, -1'**
  String get calendarRecurrenceWeekNumbersHint;

  /// No description provided for @calendarRecurrenceSetPositionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Set positions'**
  String get calendarRecurrenceSetPositionsLabel;

  /// No description provided for @calendarRecurrenceSetPositionsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1, -1'**
  String get calendarRecurrenceSetPositionsHint;

  /// No description provided for @calendarRecurrenceAdditionalDatesLabel.
  ///
  /// In en, this message translates to:
  /// **'Additional dates'**
  String get calendarRecurrenceAdditionalDatesLabel;

  /// No description provided for @calendarRecurrenceAdditionalDatesHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a date to add'**
  String get calendarRecurrenceAdditionalDatesHint;

  /// No description provided for @calendarRecurrenceExcludedDatesLabel.
  ///
  /// In en, this message translates to:
  /// **'Excluded dates'**
  String get calendarRecurrenceExcludedDatesLabel;

  /// No description provided for @calendarRecurrenceExcludedDatesHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a date to exclude'**
  String get calendarRecurrenceExcludedDatesHint;

  /// No description provided for @calendarRecurrenceTimeFiltersLabel.
  ///
  /// In en, this message translates to:
  /// **'Time filters'**
  String get calendarRecurrenceTimeFiltersLabel;

  /// No description provided for @calendarRecurrenceHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get calendarRecurrenceHoursLabel;

  /// No description provided for @calendarRecurrenceMinutesLabel.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get calendarRecurrenceMinutesLabel;

  /// No description provided for @calendarRecurrenceSecondsLabel.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get calendarRecurrenceSecondsLabel;

  /// No description provided for @calendarRecurrenceEndHeaderLabel.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get calendarRecurrenceEndHeaderLabel;

  /// No description provided for @calendarRecurrenceEndModeNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get calendarRecurrenceEndModeNever;

  /// No description provided for @calendarRecurrenceEndModeUntil.
  ///
  /// In en, this message translates to:
  /// **'On date'**
  String get calendarRecurrenceEndModeUntil;

  /// No description provided for @calendarRecurrenceEndModeCount.
  ///
  /// In en, this message translates to:
  /// **'After N occurrences'**
  String get calendarRecurrenceEndModeCount;

  /// No description provided for @calendarRecurrenceOccurrences.
  ///
  /// In en, this message translates to:
  /// **'occurrences'**
  String get calendarRecurrenceOccurrences;

  /// No description provided for @calendarRecurrenceApproxOccurrences.
  ///
  /// In en, this message translates to:
  /// **'≈ {count} occurrences'**
  String calendarRecurrenceApproxOccurrences(int count);

  /// No description provided for @calendarRecurrenceEndsOn.
  ///
  /// In en, this message translates to:
  /// **'Ends on {date}'**
  String calendarRecurrenceEndsOn(String date);

  /// No description provided for @calendarRecurrenceOrdinalEvery.
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get calendarRecurrenceOrdinalEvery;

  /// No description provided for @calendarRecurrenceOrdinalFirst.
  ///
  /// In en, this message translates to:
  /// **'1st'**
  String get calendarRecurrenceOrdinalFirst;

  /// No description provided for @calendarRecurrenceOrdinalSecond.
  ///
  /// In en, this message translates to:
  /// **'2nd'**
  String get calendarRecurrenceOrdinalSecond;

  /// No description provided for @calendarRecurrenceOrdinalThird.
  ///
  /// In en, this message translates to:
  /// **'3rd'**
  String get calendarRecurrenceOrdinalThird;

  /// No description provided for @calendarRecurrenceOrdinalFourth.
  ///
  /// In en, this message translates to:
  /// **'4th'**
  String get calendarRecurrenceOrdinalFourth;

  /// No description provided for @calendarRecurrenceOrdinalFifth.
  ///
  /// In en, this message translates to:
  /// **'5th'**
  String get calendarRecurrenceOrdinalFifth;

  /// No description provided for @calendarRecurrenceOrdinalLast.
  ///
  /// In en, this message translates to:
  /// **'Last'**
  String get calendarRecurrenceOrdinalLast;

  /// No description provided for @calendarRecurrenceOrdinalSecondLast.
  ///
  /// In en, this message translates to:
  /// **'2nd last'**
  String get calendarRecurrenceOrdinalSecondLast;

  /// No description provided for @calendarRecurrenceOrdinalThirdLast.
  ///
  /// In en, this message translates to:
  /// **'3rd last'**
  String get calendarRecurrenceOrdinalThirdLast;

  /// No description provided for @calendarRecurrenceOrdinalFourthLast.
  ///
  /// In en, this message translates to:
  /// **'4th last'**
  String get calendarRecurrenceOrdinalFourthLast;

  /// No description provided for @calendarRecurrenceOrdinalFifthLast.
  ///
  /// In en, this message translates to:
  /// **'5th last'**
  String get calendarRecurrenceOrdinalFifthLast;

  /// No description provided for @serviceAdvisoryIncidentTitle.
  ///
  /// In en, this message translates to:
  /// **'axi.im service incident'**
  String get serviceAdvisoryIncidentTitle;

  /// No description provided for @serviceAdvisoryMaintenanceTitle.
  ///
  /// In en, this message translates to:
  /// **'axi.im scheduled maintenance'**
  String get serviceAdvisoryMaintenanceTitle;

  /// No description provided for @serviceAdvisoryIncidentLabel.
  ///
  /// In en, this message translates to:
  /// **'Service incident'**
  String get serviceAdvisoryIncidentLabel;

  /// No description provided for @serviceAdvisoryMaintenanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Scheduled maintenance'**
  String get serviceAdvisoryMaintenanceLabel;

  /// No description provided for @serviceAdvisoryKindTiming.
  ///
  /// In en, this message translates to:
  /// **'{kind} · {timing}'**
  String serviceAdvisoryKindTiming(String kind, String timing);

  /// No description provided for @serviceAdvisoryScheduledFor.
  ///
  /// In en, this message translates to:
  /// **'Scheduled for {time}'**
  String serviceAdvisoryScheduledFor(String time);

  /// No description provided for @serviceAdvisoryActiveUntil.
  ///
  /// In en, this message translates to:
  /// **'Active until {time}'**
  String serviceAdvisoryActiveUntil(String time);

  /// No description provided for @serviceAdvisoryActiveSince.
  ///
  /// In en, this message translates to:
  /// **'Active since {time}'**
  String serviceAdvisoryActiveSince(String time);

  /// No description provided for @serviceAdvisoryUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String serviceAdvisoryUpdated(String time);

  /// No description provided for @serviceAdvisoryViewStatus.
  ///
  /// In en, this message translates to:
  /// **'View status'**
  String get serviceAdvisoryViewStatus;

  /// No description provided for @serviceAdvisoryDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss status notice'**
  String get serviceAdvisoryDismiss;

  /// No description provided for @linkedXmppAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Linked XMPP accounts'**
  String get linkedXmppAccountsTitle;

  /// No description provided for @linkedXmppAccountsDescription.
  ///
  /// In en, this message translates to:
  /// **'Send and receive direct messages from your other XMPP accounts.'**
  String get linkedXmppAccountsDescription;

  /// No description provided for @linkedXmppAccountsReplyNotice.
  ///
  /// In en, this message translates to:
  /// **'Choosing another account opens its separate chat with this contact. This chat keeps its original account and history.'**
  String get linkedXmppAccountsReplyNotice;

  /// No description provided for @linkedXmppAccountsDeviceNotice.
  ///
  /// In en, this message translates to:
  /// **'Connect each account separately on every device you use.'**
  String get linkedXmppAccountsDeviceNotice;

  /// No description provided for @linkedXmppLoadOlderConversations.
  ///
  /// In en, this message translates to:
  /// **'Load older conversations'**
  String get linkedXmppLoadOlderConversations;

  /// No description provided for @linkedXmppLoadOlderConversationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Includes older direct messages you sent and received. Attachment files are not downloaded.'**
  String get linkedXmppLoadOlderConversationsDescription;

  /// No description provided for @linkedXmppOlderConversationsExhausted.
  ///
  /// In en, this message translates to:
  /// **'All available linked history is loaded.'**
  String get linkedXmppOlderConversationsExhausted;

  /// No description provided for @linkedXmppAccountsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No linked XMPP accounts.'**
  String get linkedXmppAccountsEmpty;

  /// No description provided for @linkedXmppAddAccount.
  ///
  /// In en, this message translates to:
  /// **'Link XMPP account'**
  String get linkedXmppAddAccount;

  /// No description provided for @linkedXmppEditAccount.
  ///
  /// In en, this message translates to:
  /// **'Linked account settings'**
  String get linkedXmppEditAccount;

  /// No description provided for @linkedXmppAccountJidLabel.
  ///
  /// In en, this message translates to:
  /// **'JID'**
  String get linkedXmppAccountJidLabel;

  /// No description provided for @linkedXmppPasswordOptionalHint.
  ///
  /// In en, this message translates to:
  /// **'Password (leave blank to keep the current password)'**
  String get linkedXmppPasswordOptionalHint;

  /// No description provided for @linkedXmppRememberPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Remember this password on this device'**
  String get linkedXmppRememberPasswordLabel;

  /// No description provided for @linkedXmppRememberPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'If this is off, enter the password again after signing out or restarting Axichat.'**
  String get linkedXmppRememberPasswordDescription;

  /// No description provided for @linkedXmppSessionOnlyPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Your main account is not remembered, so this password is kept only until you sign out or restart Axichat.'**
  String get linkedXmppSessionOnlyPasswordDescription;

  /// No description provided for @linkedXmppCredentialStorageError.
  ///
  /// In en, this message translates to:
  /// **'Axichat could not safely access, store, or remove a linked XMPP password. Check this device\'s secure storage before continuing.'**
  String get linkedXmppCredentialStorageError;

  /// No description provided for @linkedXmppAdvancedOptions.
  ///
  /// In en, this message translates to:
  /// **'Advanced server options'**
  String get linkedXmppAdvancedOptions;

  /// No description provided for @linkedXmppHostPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'XMPP host (optional)'**
  String get linkedXmppHostPlaceholder;

  /// No description provided for @linkedXmppEndpointSecurityLabel.
  ///
  /// In en, this message translates to:
  /// **'Connection security'**
  String get linkedXmppEndpointSecurityLabel;

  /// No description provided for @linkedXmppStartTlsLabel.
  ///
  /// In en, this message translates to:
  /// **'STARTTLS'**
  String get linkedXmppStartTlsLabel;

  /// No description provided for @linkedXmppDirectTlsLabel.
  ///
  /// In en, this message translates to:
  /// **'Direct TLS'**
  String get linkedXmppDirectTlsLabel;

  /// No description provided for @linkedXmppDiscoveryDescription.
  ///
  /// In en, this message translates to:
  /// **'Leave the server fields empty to use the account domain\'s DNS settings.'**
  String get linkedXmppDiscoveryDescription;

  /// No description provided for @mucRoomBookmarkPending.
  ///
  /// In en, this message translates to:
  /// **'Room bookmark awaiting sync'**
  String get mucRoomBookmarkPending;

  /// No description provided for @draftSyncProtectedContent.
  ///
  /// In en, this message translates to:
  /// **'Kept on this device to protect the conversation'**
  String get draftSyncProtectedContent;

  /// No description provided for @contactsSortAlphabetical.
  ///
  /// In en, this message translates to:
  /// **'Alphabetical'**
  String get contactsSortAlphabetical;

  /// No description provided for @contactsSortRecentlyAdded.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get contactsSortRecentlyAdded;

  /// No description provided for @contactsSortRecentlyMessaged.
  ///
  /// In en, this message translates to:
  /// **'Recently messaged'**
  String get contactsSortRecentlyMessaged;

  /// No description provided for @contactsSaveDestination.
  ///
  /// In en, this message translates to:
  /// **'Save to'**
  String get contactsSaveDestination;

  /// No description provided for @rosterRejectionUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t confirm the rejection. Try again.'**
  String get rosterRejectionUnconfirmed;

  /// No description provided for @contactsChooseRoster.
  ///
  /// In en, this message translates to:
  /// **'Choose a roster'**
  String get contactsChooseRoster;

  /// No description provided for @contactsRoomNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Group chats can’t be added as contacts.'**
  String get contactsRoomNotAllowed;

  /// No description provided for @contactsRosterNameMismatch.
  ///
  /// In en, this message translates to:
  /// **'The server saved “{name}”. Continue to keep that name and request online status.'**
  String contactsRosterNameMismatch(String name);

  /// No description provided for @contactsRosterNameMissing.
  ///
  /// In en, this message translates to:
  /// **'The server saved the contact without a name. Continue to request online status.'**
  String get contactsRosterNameMissing;

  /// No description provided for @contactsRosterAddIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Contact saved. Try again to request their online status.'**
  String get contactsRosterAddIncomplete;

  /// No description provided for @contactsAlreadyInRoster.
  ///
  /// In en, this message translates to:
  /// **'This contact is already saved to {account}.'**
  String contactsAlreadyInRoster(String account);

  /// No description provided for @linkedXmppEnableAccount.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get linkedXmppEnableAccount;

  /// No description provided for @linkedXmppDisableAccount.
  ///
  /// In en, this message translates to:
  /// **'Disable account'**
  String get linkedXmppDisableAccount;

  /// No description provided for @linkedXmppStatusDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get linkedXmppStatusDisabled;

  /// No description provided for @linkedXmppStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused in background'**
  String get linkedXmppStatusPaused;

  /// No description provided for @linkedXmppStatusNeedsPassword.
  ///
  /// In en, this message translates to:
  /// **'Password needed'**
  String get linkedXmppStatusNeedsPassword;

  /// No description provided for @linkedXmppStatusEncryptionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Connected; OMEMO unavailable'**
  String get linkedXmppStatusEncryptionUnavailable;

  /// No description provided for @linkedAccountCheckInternet.
  ///
  /// In en, this message translates to:
  /// **'Check your internet connection and try again.'**
  String get linkedAccountCheckInternet;

  /// No description provided for @linkedAccountReconnectPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to reconnect.'**
  String get linkedAccountReconnectPassword;

  /// No description provided for @linkedXmppStatusConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get linkedXmppStatusConnectionFailed;

  /// No description provided for @linkedXmppMamUnsupportedError.
  ///
  /// In en, this message translates to:
  /// **'Archive import is unavailable because this account\'s server does not support XMPP message archives (XEP-0313).'**
  String get linkedXmppMamUnsupportedError;

  /// No description provided for @linkedXmppRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove linked account?'**
  String get linkedXmppRemoveTitle;

  /// No description provided for @linkedXmppRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'Axichat will stop connecting to {account}. Imported messages will stay in your history.'**
  String linkedXmppRemoveMessage(String account);

  /// No description provided for @linkedXmppRemoveDeviceWarning.
  ///
  /// In en, this message translates to:
  /// **'The account was removed from Axichat, but its OMEMO device could not be removed from the external server. Axichat will reuse that device if you link the account again, and will retry removal the next time you remove it.'**
  String get linkedXmppRemoveDeviceWarning;

  /// No description provided for @linkedXmppPrincipalAccountError.
  ///
  /// In en, this message translates to:
  /// **'Link an account other than your main Axichat account.'**
  String get linkedXmppPrincipalAccountError;

  /// Validation error when trying to link a hosted @axi.im account.
  ///
  /// In en, this message translates to:
  /// **'You can’t link an @axi.im account.'**
  String get linkedAxiImAccountError;

  /// No description provided for @linkedXmppPortError.
  ///
  /// In en, this message translates to:
  /// **'Enter a port from 1 to 65535.'**
  String get linkedXmppPortError;

  /// No description provided for @linkedXmppServerFieldsError.
  ///
  /// In en, this message translates to:
  /// **'Enter both an XMPP host and port, or leave both blank.'**
  String get linkedXmppServerFieldsError;

  /// No description provided for @chatEncryptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Message encryption'**
  String get chatEncryptionTitle;

  /// No description provided for @chatEncryptionOmemoOption.
  ///
  /// In en, this message translates to:
  /// **'OMEMO'**
  String get chatEncryptionOmemoOption;

  /// No description provided for @chatEncryptionPlaintextOption.
  ///
  /// In en, this message translates to:
  /// **'Plaintext'**
  String get chatEncryptionPlaintextOption;

  /// No description provided for @chatPlaintextConfirmation.
  ///
  /// In en, this message translates to:
  /// **'New messages in this chat will be sent without end-to-end encryption.'**
  String get chatPlaintextConfirmation;

  /// No description provided for @chatEncryptionDescription.
  ///
  /// In en, this message translates to:
  /// **'OMEMO encrypts message bodies and files, but new devices may not decrypt older archived messages. Reactions and invitations require compatible devices. Servers can still see typing indicators, delivery and read receipts, and routing metadata.'**
  String get chatEncryptionDescription;

  /// No description provided for @chatEncryptionEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Encrypt messages'**
  String get chatEncryptionEnableAction;

  /// No description provided for @chatEncryptionDisableAction.
  ///
  /// In en, this message translates to:
  /// **'Turn off encryption'**
  String get chatEncryptionDisableAction;

  /// No description provided for @chatEncryptionLearnMore.
  ///
  /// In en, this message translates to:
  /// **'Learn more'**
  String get chatEncryptionLearnMore;

  /// No description provided for @chatEncryptionShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get chatEncryptionShowLess;

  /// No description provided for @chatEncryptionNotForDeviceExplanation.
  ///
  /// In en, this message translates to:
  /// **'This message was encrypted for other devices. This is normal for older messages when you sign in on a new device. A device that received it may still show it. Repairing encryption or turning it off cannot unlock this message.'**
  String get chatEncryptionNotForDeviceExplanation;

  /// No description provided for @chatEncryptionMissingKeyExplanation.
  ///
  /// In en, this message translates to:
  /// **'This device does not have the key needed to read this message. Repair cannot recreate that key. Another device that received it may still have a readable copy.'**
  String get chatEncryptionMissingKeyExplanation;

  /// No description provided for @chatEncryptionMissingSessionExplanation.
  ///
  /// In en, this message translates to:
  /// **'This device does not have the encryption session needed to read this message. This can happen after reinstalling or resetting encryption. Another device that received it may still have a readable copy.'**
  String get chatEncryptionMissingSessionExplanation;

  /// No description provided for @chatEncryptionRepairExplanation.
  ///
  /// In en, this message translates to:
  /// **'The encryption session with the sending device could not process this message. Repair sets up a fresh session for future messages; it does not guarantee recovery of this one. The sender may need to send it again.'**
  String get chatEncryptionRepairExplanation;

  /// No description provided for @chatEncryptionRecipientExplanation.
  ///
  /// In en, this message translates to:
  /// **'No compatible encryption devices are available for this contact. They may need to open a client that supports legacy OMEMO. Retry once their devices are available. Turning off encryption changes future sends; it does not resend this message.'**
  String get chatEncryptionRecipientExplanation;

  /// No description provided for @chatEncryptionRecipientKeyExplanation.
  ///
  /// In en, this message translates to:
  /// **'Axichat could not retrieve usable encryption keys for this contact\'s devices. Their client or server may be temporarily unavailable. Try again after reconnecting or after your contact opens their client.'**
  String get chatEncryptionRecipientKeyExplanation;

  /// No description provided for @chatEncryptionOwnDeviceExplanation.
  ///
  /// In en, this message translates to:
  /// **'Axichat could not publish this device\'s encryption keys to your server. Contacts need them to send you encrypted messages. Reconnect and try again.'**
  String get chatEncryptionOwnDeviceExplanation;

  /// No description provided for @chatComposerEncryptedMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Send encrypted message'**
  String get chatComposerEncryptedMessageHint;

  /// No description provided for @chatComposerPlaintextMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Send plaintext message'**
  String get chatComposerPlaintextMessageHint;

  /// No description provided for @chatReceivedThroughLabel.
  ///
  /// In en, this message translates to:
  /// **'Received through {address}'**
  String chatReceivedThroughLabel(String address);

  /// No description provided for @chatSendingFromLabel.
  ///
  /// In en, this message translates to:
  /// **'Sending from {address}'**
  String chatSendingFromLabel(String address);

  /// No description provided for @chatMessageDetailsReceivedThroughLabel.
  ///
  /// In en, this message translates to:
  /// **'Received through'**
  String get chatMessageDetailsReceivedThroughLabel;

  /// No description provided for @chatMessageDetailsSendingFromLabel.
  ///
  /// In en, this message translates to:
  /// **'Sending from'**
  String get chatMessageDetailsSendingFromLabel;

  /// No description provided for @chatsAllAccounts.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get chatsAllAccounts;

  /// No description provided for @chatsFilterAccounts.
  ///
  /// In en, this message translates to:
  /// **'Filter by account'**
  String get chatsFilterAccounts;

  /// No description provided for @chatsAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Account: {address}'**
  String chatsAccountLabel(String address);

  /// No description provided for @chatExternalMailboxAuthenticationRequired.
  ///
  /// In en, this message translates to:
  /// **'Reconnect this mailbox in Settings to send from it, or continue from your main account.'**
  String get chatExternalMailboxAuthenticationRequired;

  /// No description provided for @chatExternalMailboxUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This mailbox is unavailable on this device. You can continue from your main account.'**
  String get chatExternalMailboxUnavailable;

  /// No description provided for @chatLinkedContinueFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the chat for your main account. Your message has been kept here. Try again.'**
  String get chatLinkedContinueFailed;

  /// No description provided for @chatLinkedContinueAs.
  ///
  /// In en, this message translates to:
  /// **'Continue as {address}'**
  String chatLinkedContinueAs(String address);

  /// No description provided for @chatLinkedContinueDescription.
  ///
  /// In en, this message translates to:
  /// **'Open a separate chat with this contact using your main account. This chat keeps its original account and history.'**
  String get chatLinkedContinueDescription;

  /// No description provided for @chatLinkedRelatedHistory.
  ///
  /// In en, this message translates to:
  /// **'Linked account history'**
  String get chatLinkedRelatedHistory;

  /// No description provided for @chatLinkedViewHistory.
  ///
  /// In en, this message translates to:
  /// **'View conversation'**
  String get chatLinkedViewHistory;

  /// No description provided for @chatHistoryImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get chatHistoryImage;

  /// No description provided for @chatHistoryVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get chatHistoryVideo;

  /// No description provided for @chatHistoryFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get chatHistoryFile;

  /// No description provided for @chatLinkedUnread.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread linked message} other{{count} unread linked messages}}'**
  String chatLinkedUnread(int count);

  /// No description provided for @omemoFallbackBody.
  ///
  /// In en, this message translates to:
  /// **'I sent you an OMEMO-encrypted message, but your client does not support it.'**
  String get omemoFallbackBody;

  /// No description provided for @commonWorking.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get commonWorking;

  /// No description provided for @composerPendingRecipientRequired.
  ///
  /// In en, this message translates to:
  /// **'Add or clear the pending recipient before continuing.'**
  String get composerPendingRecipientRequired;

  /// No description provided for @chatsUnreadOnly.
  ///
  /// In en, this message translates to:
  /// **'Unread only'**
  String get chatsUnreadOnly;

  /// No description provided for @chatsUnreadFilteredEmpty.
  ///
  /// In en, this message translates to:
  /// **'No unread conversations match these filters'**
  String get chatsUnreadFilteredEmpty;

  /// No description provided for @focusRegionNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get focusRegionNavigation;

  /// No description provided for @focusRegionList.
  ///
  /// In en, this message translates to:
  /// **'Active list'**
  String get focusRegionList;

  /// No description provided for @focusRegionComposer.
  ///
  /// In en, this message translates to:
  /// **'Message composer'**
  String get focusRegionComposer;

  /// No description provided for @calendarMonthViewAllEvents.
  ///
  /// In en, this message translates to:
  /// **'View all events'**
  String get calendarMonthViewAllEvents;

  /// No description provided for @calendarMonthDateSummary.
  ///
  /// In en, this message translates to:
  /// **'{date}: {eventCount} events, {meetingCount} meetings'**
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  );

  /// No description provided for @chatHistoryFirstUnread.
  ///
  /// In en, this message translates to:
  /// **'First unread'**
  String get chatHistoryFirstUnread;

  /// No description provided for @chatHistoryLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get chatHistoryLatest;

  /// No description provided for @chatHistoryLoadOlder.
  ///
  /// In en, this message translates to:
  /// **'Load older messages'**
  String get chatHistoryLoadOlder;

  /// No description provided for @chatHistoryWrite.
  ///
  /// In en, this message translates to:
  /// **'Write a message'**
  String get chatHistoryWrite;

  /// No description provided for @chatHistoryEnterMessage.
  ///
  /// In en, this message translates to:
  /// **'Read message'**
  String get chatHistoryEnterMessage;

  /// No description provided for @chatHistoryReturnToMessage.
  ///
  /// In en, this message translates to:
  /// **'Return to message'**
  String get chatHistoryReturnToMessage;

  /// No description provided for @chatHistoryTargetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This message is no longer available.'**
  String get chatHistoryTargetUnavailable;

  /// No description provided for @contactsRequestsAction.
  ///
  /// In en, this message translates to:
  /// **'XMPP contact invitations ({count})'**
  String contactsRequestsAction(int count);

  /// No description provided for @contactsRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'XMPP contact invitations'**
  String get contactsRequestsTitle;

  /// No description provided for @rosterAcceptRequest.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get rosterAcceptRequest;

  /// No description provided for @rosterRejectRequest.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get rosterRejectRequest;

  /// No description provided for @rosterAcceptRequestLabel.
  ///
  /// In en, this message translates to:
  /// **'Accept contact request from {jid}'**
  String rosterAcceptRequestLabel(String jid);

  /// No description provided for @rosterRejectRequestLabel.
  ///
  /// In en, this message translates to:
  /// **'Reject contact request from {jid}'**
  String rosterRejectRequestLabel(String jid);

  /// No description provided for @calendarScheduleTaskSummary.
  ///
  /// In en, this message translates to:
  /// **'Task: {title}, {date}, {timeRange}, {status}'**
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  );

  /// No description provided for @calendarScheduleMeetingSummary.
  ///
  /// In en, this message translates to:
  /// **'Meeting: {title}, {date}, {timeRange}'**
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  );

  /// No description provided for @calendarScheduleDayEventSummary.
  ///
  /// In en, this message translates to:
  /// **'All-day event: {title}, {date}'**
  String calendarScheduleDayEventSummary(String title, String date);

  /// No description provided for @calendarScheduleAllDayMeetingSummary.
  ///
  /// In en, this message translates to:
  /// **'All-day meeting: {title}, {date}'**
  String calendarScheduleAllDayMeetingSummary(String title, String date);

  /// No description provided for @commonPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get commonPlay;

  /// No description provided for @commonPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get commonPause;

  /// No description provided for @authShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get authHidePassword;

  /// No description provided for @debugDeleteStoredCredentials.
  ///
  /// In en, this message translates to:
  /// **'Delete stored credentials'**
  String get debugDeleteStoredCredentials;

  /// No description provided for @calendarRemoveFromPathLabel.
  ///
  /// In en, this message translates to:
  /// **'Remove from {name}'**
  String calendarRemoveFromPathLabel(String name);

  /// No description provided for @keyboardHelpFocus.
  ///
  /// In en, this message translates to:
  /// **'Tab and Shift+Tab move between controls. F6 and Shift+F6 move between app regions.'**
  String get keyboardHelpFocus;

  /// No description provided for @keyboardHelpCollections.
  ///
  /// In en, this message translates to:
  /// **'Use arrow keys and Home/End within lists and menus. Tab leaves the list. Enter or Space activates an action.'**
  String get keyboardHelpCollections;

  /// No description provided for @keyboardHelpReading.
  ///
  /// In en, this message translates to:
  /// **'In message history, Enter opens a message’s content. Escape or Return to message returns to its summary. Text fields keep their normal editing keys.'**
  String get keyboardHelpReading;

  /// No description provided for @keyboardHelpSurfaces.
  ///
  /// In en, this message translates to:
  /// **'Escape closes the innermost menu or dialog and returns to its opener. Back and Close controls are also available.'**
  String get keyboardHelpSurfaces;

  /// No description provided for @keyboardHelpRecipients.
  ///
  /// In en, this message translates to:
  /// **'Accept a recipient with Enter, a suggestion, or Add. Tab never adds one. Resolve pending recipient text before sending.'**
  String get keyboardHelpRecipients;

  /// No description provided for @emailHtmlPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing message…'**
  String get emailHtmlPreparing;

  /// No description provided for @emailHtmlPreparationFailed.
  ///
  /// In en, this message translates to:
  /// **'The message could not be prepared. Try again.'**
  String get emailHtmlPreparationFailed;

  /// No description provided for @emailHtmlBudgetExceeded.
  ///
  /// In en, this message translates to:
  /// **'This message is too large or complex to display completely.'**
  String get emailHtmlBudgetExceeded;

  /// No description provided for @emailHtmlRowHeader.
  ///
  /// In en, this message translates to:
  /// **'Row header'**
  String get emailHtmlRowHeader;

  /// No description provided for @recoveryCopySecret.
  ///
  /// In en, this message translates to:
  /// **'Copy authenticator secret'**
  String get recoveryCopySecret;

  /// No description provided for @recoveryCopySetupUri.
  ///
  /// In en, this message translates to:
  /// **'Copy authenticator setup link'**
  String get recoveryCopySetupUri;

  /// No description provided for @avatarCropLeftLabel.
  ///
  /// In en, this message translates to:
  /// **'Left position (pixels)'**
  String get avatarCropLeftLabel;

  /// No description provided for @avatarCropTopLabel.
  ///
  /// In en, this message translates to:
  /// **'Top position (pixels)'**
  String get avatarCropTopLabel;

  /// No description provided for @avatarCropSideLabel.
  ///
  /// In en, this message translates to:
  /// **'Square size (pixels)'**
  String get avatarCropSideLabel;

  /// No description provided for @avatarCropApply.
  ///
  /// In en, this message translates to:
  /// **'Apply crop'**
  String get avatarCropApply;

  /// No description provided for @avatarCropReset.
  ///
  /// In en, this message translates to:
  /// **'Center crop'**
  String get avatarCropReset;

  /// No description provided for @avatarCropInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a square crop within the image bounds.'**
  String get avatarCropInvalid;

  /// No description provided for @attachmentPdfLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading document…'**
  String get attachmentPdfLoading;

  /// No description provided for @attachmentPdfOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'This document could not be opened.'**
  String get attachmentPdfOpenFailed;

  /// No description provided for @attachmentPdfPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the document password.'**
  String get attachmentPdfPasswordRequired;

  /// No description provided for @attachmentPdfPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'The password was not accepted. Try again.'**
  String get attachmentPdfPasswordIncorrect;

  /// No description provided for @attachmentPdfPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Document password'**
  String get attachmentPdfPasswordLabel;

  /// No description provided for @attachmentPdfUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock document'**
  String get attachmentPdfUnlock;

  /// Current PDF page and total number of pages.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pageCount}'**
  String attachmentPdfPageSummary(int page, int pageCount);

  /// No description provided for @attachmentPdfPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get attachmentPdfPreviousPage;

  /// No description provided for @attachmentPdfNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get attachmentPdfNextPage;

  /// No description provided for @attachmentPdfShowText.
  ///
  /// In en, this message translates to:
  /// **'Read page text'**
  String get attachmentPdfShowText;

  /// No description provided for @attachmentPdfShowDocument.
  ///
  /// In en, this message translates to:
  /// **'Show document'**
  String get attachmentPdfShowDocument;

  /// No description provided for @attachmentPdfPageLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading page text…'**
  String get attachmentPdfPageLoading;

  /// No description provided for @attachmentPdfPageFailed.
  ///
  /// In en, this message translates to:
  /// **'Text could not be read from this page.'**
  String get attachmentPdfPageFailed;

  /// No description provided for @attachmentPdfImageOnly.
  ///
  /// In en, this message translates to:
  /// **'This page has no extractable text. It may contain an image or scanned text.'**
  String get attachmentPdfImageOnly;

  /// No description provided for @attachmentPdfEmpty.
  ///
  /// In en, this message translates to:
  /// **'This document has no pages.'**
  String get attachmentPdfEmpty;

  /// No description provided for @attachmentPdfPageLinks.
  ///
  /// In en, this message translates to:
  /// **'Page links'**
  String get attachmentPdfPageLinks;

  /// An internal PDF link to a numbered page.
  ///
  /// In en, this message translates to:
  /// **'Go to page {page}'**
  String attachmentPdfGoToPage(int page);

  /// No description provided for @attachmentPdfTextTruncated.
  ///
  /// In en, this message translates to:
  /// **'Only the beginning of this page is shown.'**
  String get attachmentPdfTextTruncated;

  /// No description provided for @attachmentDownloadVideo.
  ///
  /// In en, this message translates to:
  /// **'Download video'**
  String get attachmentDownloadVideo;

  /// No description provided for @attachmentPlayVideo.
  ///
  /// In en, this message translates to:
  /// **'Play video'**
  String get attachmentPlayVideo;

  /// No description provided for @attachmentPauseVideo.
  ///
  /// In en, this message translates to:
  /// **'Pause video'**
  String get attachmentPauseVideo;

  /// No description provided for @avatarApplyColor.
  ///
  /// In en, this message translates to:
  /// **'Apply color'**
  String get avatarApplyColor;

  /// No description provided for @avatarColorCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Color code (AARRGGBB)'**
  String get avatarColorCodeLabel;

  /// No description provided for @avatarColorCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter 8 hexadecimal digits: alpha, red, green, blue.'**
  String get avatarColorCodeInvalid;

  /// No description provided for @avatarColorPresetAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent'**
  String get avatarColorPresetAccent;

  /// No description provided for @avatarColorPresetPrimary.
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get avatarColorPresetPrimary;

  /// No description provided for @avatarColorPresetSecondary.
  ///
  /// In en, this message translates to:
  /// **'Secondary'**
  String get avatarColorPresetSecondary;

  /// No description provided for @avatarColorPresetCard.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get avatarColorPresetCard;

  /// No description provided for @avatarColorPresetBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get avatarColorPresetBackground;

  /// No description provided for @avatarColorPresetForeground.
  ///
  /// In en, this message translates to:
  /// **'Muted foreground'**
  String get avatarColorPresetForeground;

  /// No description provided for @accessibilityMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get accessibilityMoveUp;

  /// No description provided for @accessibilityMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get accessibilityMoveDown;

  /// No description provided for @accessibilityMoveFirst.
  ///
  /// In en, this message translates to:
  /// **'Move to first'**
  String get accessibilityMoveFirst;

  /// No description provided for @accessibilityMoveLast.
  ///
  /// In en, this message translates to:
  /// **'Move to last'**
  String get accessibilityMoveLast;

  /// No description provided for @calendarSidebarWidth.
  ///
  /// In en, this message translates to:
  /// **'Sidebar width'**
  String get calendarSidebarWidth;

  /// No description provided for @calendarSidebarWidthNarrow.
  ///
  /// In en, this message translates to:
  /// **'Narrow'**
  String get calendarSidebarWidthNarrow;

  /// No description provided for @calendarSidebarWidthDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get calendarSidebarWidthDefault;

  /// No description provided for @calendarSidebarWidthWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get calendarSidebarWidthWide;

  /// No description provided for @calendarDayEventEditSeries.
  ///
  /// In en, this message translates to:
  /// **'Edit series'**
  String get calendarDayEventEditSeries;

  /// No description provided for @calendarDayEventSeriesScope.
  ///
  /// In en, this message translates to:
  /// **'Changes apply to every occurrence in this series.'**
  String get calendarDayEventSeriesScope;

  /// No description provided for @calendarDayEventSaveSeries.
  ///
  /// In en, this message translates to:
  /// **'Save series'**
  String get calendarDayEventSaveSeries;

  /// No description provided for @calendarDayEventDeleteSeries.
  ///
  /// In en, this message translates to:
  /// **'Delete series'**
  String get calendarDayEventDeleteSeries;

  /// No description provided for @calendarOccurrenceScopeTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply schedule changes to'**
  String get calendarOccurrenceScopeTitle;

  /// No description provided for @calendarOccurrenceScopeInstance.
  ///
  /// In en, this message translates to:
  /// **'This instance'**
  String get calendarOccurrenceScopeInstance;

  /// No description provided for @calendarOccurrenceScopeFuture.
  ///
  /// In en, this message translates to:
  /// **'This and future instances'**
  String get calendarOccurrenceScopeFuture;

  /// No description provided for @calendarOccurrenceSeriesScope.
  ///
  /// In en, this message translates to:
  /// **'Completion applies to this instance. Title, description, location, priority, checklist, deadline, reminders, recurrence, and other details apply to the entire series.'**
  String get calendarOccurrenceSeriesScope;

  /// No description provided for @calendarTaskUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This task is no longer available. Close the editor and select it again.'**
  String get calendarTaskUnavailable;

  /// No description provided for @calendarPasteTask.
  ///
  /// In en, this message translates to:
  /// **'Paste task…'**
  String get calendarPasteTask;

  /// No description provided for @attachmentZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get attachmentZoomIn;

  /// No description provided for @attachmentZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get attachmentZoomOut;

  /// No description provided for @attachmentFitImage.
  ///
  /// In en, this message translates to:
  /// **'Fit image'**
  String get attachmentFitImage;

  /// No description provided for @attachmentEnterFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Enter fullscreen'**
  String get attachmentEnterFullscreen;

  /// No description provided for @attachmentExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit fullscreen'**
  String get attachmentExitFullscreen;

  /// No description provided for @attachmentAlreadyZoomedIn.
  ///
  /// In en, this message translates to:
  /// **'Already zoomed in'**
  String get attachmentAlreadyZoomedIn;

  /// No description provided for @attachmentAlreadyZoomedOut.
  ///
  /// In en, this message translates to:
  /// **'Already zoomed out'**
  String get attachmentAlreadyZoomedOut;

  /// No description provided for @attachmentImageNavigationHint.
  ///
  /// In en, this message translates to:
  /// **'Use arrow keys to pan.'**
  String get attachmentImageNavigationHint;

  /// No description provided for @backgroundMessagingWaitingForNetwork.
  ///
  /// In en, this message translates to:
  /// **'Waiting for network'**
  String get backgroundMessagingWaitingForNetwork;

  /// No description provided for @backgroundMessagingPartiallyConnected.
  ///
  /// In en, this message translates to:
  /// **'Some messaging accounts are disconnected'**
  String get backgroundMessagingPartiallyConnected;

  /// No description provided for @backgroundMessagingActionRequired.
  ///
  /// In en, this message translates to:
  /// **'Open Axichat to restore messaging'**
  String get backgroundMessagingActionRequired;

  /// No description provided for @backgroundMessagingReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get backgroundMessagingReconnecting;

  /// No description provided for @chatsThruAccount.
  ///
  /// In en, this message translates to:
  /// **'Thru: {address}'**
  String chatsThruAccount(String address);

  /// No description provided for @chatsLinkedThrough.
  ///
  /// In en, this message translates to:
  /// **'Linked through: {address}'**
  String chatsLinkedThrough(String address);

  /// No description provided for @calendarQuickAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick add'**
  String get calendarQuickAddTitle;

  /// No description provided for @calendarQuickAddMeeting.
  ///
  /// In en, this message translates to:
  /// **'Quick add meeting'**
  String get calendarQuickAddMeeting;

  /// No description provided for @profileConnectChatAccounts.
  ///
  /// In en, this message translates to:
  /// **'Connect existing chat accounts'**
  String get profileConnectChatAccounts;

  /// No description provided for @profileConnectEmailAccounts.
  ///
  /// In en, this message translates to:
  /// **'Connect existing email accounts'**
  String get profileConnectEmailAccounts;

  /// No description provided for @calendarLinkFormatHint.
  ///
  /// In en, this message translates to:
  /// **'Include the link scheme, for example https://example.com.'**
  String get calendarLinkFormatHint;

  /// No description provided for @calendarLatitudeFormatHint.
  ///
  /// In en, this message translates to:
  /// **'Decimal degrees, −90 to 90.'**
  String get calendarLatitudeFormatHint;

  /// No description provided for @calendarLongitudeFormatHint.
  ///
  /// In en, this message translates to:
  /// **'Decimal degrees, −180 to 180.'**
  String get calendarLongitudeFormatHint;

  /// No description provided for @calendarCoordinatesInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter both coordinates within the indicated ranges.'**
  String get calendarCoordinatesInvalid;

  /// No description provided for @meetingTimedLabel.
  ///
  /// In en, this message translates to:
  /// **'Timed'**
  String get meetingTimedLabel;

  /// No description provided for @meetingWhenLabel.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get meetingWhenLabel;

  /// No description provided for @meetingWhereLabel.
  ///
  /// In en, this message translates to:
  /// **'Location and joining'**
  String get meetingWhereLabel;

  /// No description provided for @meetingLocalAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get meetingLocalAccountLabel;

  /// No description provided for @meetingAttendeesTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendees'**
  String get meetingAttendeesTitle;

  /// No description provided for @meetingYourResponseTitle.
  ///
  /// In en, this message translates to:
  /// **'Respond to invitation'**
  String get meetingYourResponseTitle;

  /// No description provided for @meetingManageTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage meeting'**
  String get meetingManageTitle;

  /// No description provided for @meetingInvitationStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Invitation status'**
  String get meetingInvitationStatusLabel;

  /// No description provided for @meetingDisplayedTimeZoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Displayed time zone'**
  String get meetingDisplayedTimeZoneLabel;

  /// No description provided for @meetingInvitationTimeZoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Invitation time zone'**
  String get meetingInvitationTimeZoneLabel;

  /// No description provided for @meetingFloatingTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Floating time (no time zone)'**
  String get meetingFloatingTimeLabel;

  /// No description provided for @meetingPrivateAttendanceHint.
  ///
  /// In en, this message translates to:
  /// **'Your attendance is private. No email will be sent.'**
  String get meetingPrivateAttendanceHint;

  /// No description provided for @meetingOrganizerNotNotified.
  ///
  /// In en, this message translates to:
  /// **'Attendance saved. Organizer not notified.'**
  String get meetingOrganizerNotNotified;

  /// No description provided for @meetingAttendanceSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your attendance. Try again.'**
  String get meetingAttendanceSaveFailed;

  /// No description provided for @meetingAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Your attendance'**
  String get meetingAttendanceTitle;

  /// No description provided for @meetingOrganizerTitle.
  ///
  /// In en, this message translates to:
  /// **'Organizer'**
  String get meetingOrganizerTitle;

  /// No description provided for @verificationAdvancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced encryption'**
  String get verificationAdvancedTitle;

  /// No description provided for @verificationCompareDescription.
  ///
  /// In en, this message translates to:
  /// **'Only mark a device verified after its fingerprint matches one you checked in person or through a trusted channel. If you verify a device here, new fingerprints for that address will need your approval on this installation.'**
  String get verificationCompareDescription;

  /// No description provided for @verificationRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh devices'**
  String get verificationRefresh;

  /// No description provided for @verificationOwnDevices.
  ///
  /// In en, this message translates to:
  /// **'Your devices'**
  String get verificationOwnDevices;

  /// No description provided for @verificationContactDevices.
  ///
  /// In en, this message translates to:
  /// **'Contact’s devices'**
  String get verificationContactDevices;

  /// No description provided for @verificationInactiveDevices.
  ///
  /// In en, this message translates to:
  /// **'Inactive devices'**
  String get verificationInactiveDevices;

  /// No description provided for @verificationInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get verificationInactive;

  /// No description provided for @verificationNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get verificationNeedsReview;

  /// No description provided for @verificationAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed, not verified'**
  String get verificationAllowed;

  /// No description provided for @verificationBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get verificationBlocked;

  /// No description provided for @verificationCompromised.
  ///
  /// In en, this message translates to:
  /// **'Compromised'**
  String get verificationCompromised;

  /// No description provided for @verificationMarkVerified.
  ///
  /// In en, this message translates to:
  /// **'Mark verified'**
  String get verificationMarkVerified;

  /// No description provided for @verificationAllowUnverified.
  ///
  /// In en, this message translates to:
  /// **'Allow without verification'**
  String get verificationAllowUnverified;

  /// No description provided for @verificationBlock.
  ///
  /// In en, this message translates to:
  /// **'Block device'**
  String get verificationBlock;

  /// No description provided for @verificationRepair.
  ///
  /// In en, this message translates to:
  /// **'Repair encryption'**
  String get verificationRepair;

  /// No description provided for @verificationKeyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Encryption key unavailable. Refresh devices to try again.'**
  String get verificationKeyUnavailable;

  /// No description provided for @verificationReviewNotice.
  ///
  /// In en, this message translates to:
  /// **'New encryption device needs review'**
  String get verificationReviewNotice;

  /// No description provided for @messageErrorOmemoSessionRepairRequired.
  ///
  /// In en, this message translates to:
  /// **'Could not decrypt this message.'**
  String get messageErrorOmemoSessionRepairRequired;

  /// No description provided for @verificationRepairDescription.
  ///
  /// In en, this message translates to:
  /// **'Repair reconnects this device’s encryption session. It cannot recover messages that were never encrypted for this device.'**
  String get verificationRepairDescription;

  /// No description provided for @verificationRepairRequested.
  ///
  /// In en, this message translates to:
  /// **'Repair requested'**
  String get verificationRepairRequested;

  /// Provider shown for setup guidance when a direct connection is unavailable.
  ///
  /// In en, this message translates to:
  /// **'{provider} (unavailable)'**
  String emailProviderUnavailable(String provider);

  /// No description provided for @emailProviderOther.
  ///
  /// In en, this message translates to:
  /// **'Other / custom domain'**
  String get emailProviderOther;

  /// No description provided for @linkedXmppCredentialsRejected.
  ///
  /// In en, this message translates to:
  /// **'The server rejected sign-in. Check the account address and password.'**
  String get linkedXmppCredentialsRejected;

  /// No description provided for @emailPresetMismatch.
  ///
  /// In en, this message translates to:
  /// **'Choose the provider for this email domain or select Other / custom domain.'**
  String get emailPresetMismatch;

  /// No description provided for @emailPresetDomainError.
  ///
  /// In en, this message translates to:
  /// **'{domain} doesn’t match the {provider} preset. Change the address or choose another provider.'**
  String emailPresetDomainError(String domain, String provider);

  /// No description provided for @emailChooseProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose your email provider'**
  String get emailChooseProvider;

  /// No description provided for @emailProviderHelpLink.
  ///
  /// In en, this message translates to:
  /// **'Provider setup and troubleshooting'**
  String get emailProviderHelpLink;

  /// No description provided for @emailProviderGmailHelp.
  ///
  /// In en, this message translates to:
  /// **'Use an app password with 2-Step Verification. Some managed accounts and Advanced Protection accounts cannot create app passwords.'**
  String get emailProviderGmailHelp;

  /// No description provided for @emailProviderFastmailHelp.
  ///
  /// In en, this message translates to:
  /// **'Create an app password with mail access. The Basic plan does not include IMAP/SMTP access.'**
  String get emailProviderFastmailHelp;

  /// No description provided for @emailProviderAppPasswordHelp.
  ///
  /// In en, this message translates to:
  /// **'Create a password for this email app in your provider’s security settings. Enable IMAP access if required. See the provider’s instructions for account restrictions.'**
  String get emailProviderAppPasswordHelp;

  /// No description provided for @emailProviderEnableImapHelp.
  ///
  /// In en, this message translates to:
  /// **'Enable IMAP in your provider’s settings. Use an app password where required. Check regional server settings in the provider’s guide.'**
  String get emailProviderEnableImapHelp;

  /// No description provided for @emailProviderMailComHelp.
  ///
  /// In en, this message translates to:
  /// **'IMAP/SMTP requires mail.com Premium and must be enabled in mailbox settings. Use an app password if your account requires one.'**
  String get emailProviderMailComHelp;

  /// No description provided for @emailProviderZohoHelp.
  ///
  /// In en, this message translates to:
  /// **'This preset uses Zoho’s US personal-account servers. For organization accounts or another region, use manual settings with the server names shown in Zoho Mail. Enable IMAP and check your plan’s eligibility.'**
  String get emailProviderZohoHelp;

  /// No description provided for @emailProviderTelekomHelp.
  ///
  /// In en, this message translates to:
  /// **'Use Telekom’s separate password for email programs, not your web login password.'**
  String get emailProviderTelekomHelp;

  /// No description provided for @emailProviderPasswordHelp.
  ///
  /// In en, this message translates to:
  /// **'Use the credentials specified by your provider. With two-factor authentication, a separate app password may be required. For aliases or custom domains, check the required login name.'**
  String get emailProviderPasswordHelp;

  /// No description provided for @emailProviderMicrosoftUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Direct Outlook and Microsoft 365 connections are not supported yet. You can forward incoming mail to your axi.im address instead. Forwarding does not synchronize the original mailbox.'**
  String get emailProviderMicrosoftUnsupported;

  /// No description provided for @emailProviderOtherHelp.
  ///
  /// In en, this message translates to:
  /// **'Use a provider that allows password-based IMAP and SMTP with TLS or STARTTLS. Open Advanced settings and enter the server details supplied by your provider. Automatic discovery is not available.'**
  String get emailProviderOtherHelp;

  /// No description provided for @emailSetupPreset.
  ///
  /// In en, this message translates to:
  /// **'Provider preset'**
  String get emailSetupPreset;

  /// No description provided for @emailSetupManual.
  ///
  /// In en, this message translates to:
  /// **'Manual settings'**
  String get emailSetupManual;

  /// No description provided for @emailServerSettings.
  ///
  /// In en, this message translates to:
  /// **'Server settings'**
  String get emailServerSettings;

  /// No description provided for @emailIncomingServer.
  ///
  /// In en, this message translates to:
  /// **'Incoming mail (IMAP)'**
  String get emailIncomingServer;

  /// No description provided for @emailOutgoingServer.
  ///
  /// In en, this message translates to:
  /// **'Outgoing mail (SMTP)'**
  String get emailOutgoingServer;

  /// No description provided for @emailServerHost.
  ///
  /// In en, this message translates to:
  /// **'Server hostname'**
  String get emailServerHost;

  /// No description provided for @emailServerPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get emailServerPort;

  /// No description provided for @emailServerUsername.
  ///
  /// In en, this message translates to:
  /// **'Login name'**
  String get emailServerUsername;

  /// No description provided for @emailSameCredentials.
  ///
  /// In en, this message translates to:
  /// **'Use the incoming password for outgoing mail'**
  String get emailSameCredentials;

  /// No description provided for @emailOutgoingPassword.
  ///
  /// In en, this message translates to:
  /// **'Outgoing mail password'**
  String get emailOutgoingPassword;

  /// No description provided for @emailAccountConfigured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get emailAccountConfigured;

  /// No description provided for @emailAccountConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get emailAccountConnecting;

  /// No description provided for @emailAccountOffline.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get emailAccountOffline;

  /// No description provided for @emailAccountError.
  ///
  /// In en, this message translates to:
  /// **'Connection error'**
  String get emailAccountError;

  /// No description provided for @emailSetupMissingOutgoingPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter the outgoing mail password in Advanced settings.'**
  String get emailSetupMissingOutgoingPassword;

  /// No description provided for @emailSetupInvalidSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Advanced settings and check both server names, ports, security modes, and login names.'**
  String get emailSetupInvalidSettings;

  /// No description provided for @emailSetupNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the mail server. Check your connection and server settings, then try again.'**
  String get emailSetupNetworkError;

  /// No description provided for @emailSetupTimeout.
  ///
  /// In en, this message translates to:
  /// **'The connection timed out. Check your internet connection and server settings, then try again.'**
  String get emailSetupTimeout;

  /// No description provided for @emailSetupCertificateError.
  ///
  /// In en, this message translates to:
  /// **'The server’s secure connection could not be verified. Check the server name and certificate with your provider.'**
  String get emailSetupCertificateError;

  /// No description provided for @emailSetupStorageError.
  ///
  /// In en, this message translates to:
  /// **'Account settings could not be saved. Check available storage and try again.'**
  String get emailSetupStorageError;

  /// No description provided for @emailInitializationError.
  ///
  /// In en, this message translates to:
  /// **'Email storage could not be opened on this device. Restart Axichat and try again.'**
  String get emailInitializationError;

  /// No description provided for @emailSetupBusy.
  ///
  /// In en, this message translates to:
  /// **'Another account operation is still running. Please wait for it to finish.'**
  String get emailSetupBusy;

  /// No description provided for @emailSetupRecoveryRequired.
  ///
  /// In en, this message translates to:
  /// **'The account operation is still finishing. Its result is not yet known. Wait before making another change. If this persists, restart Axichat and check the account settings.'**
  String get emailSetupRecoveryRequired;

  /// No description provided for @emailAdvancedSettings.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get emailAdvancedSettings;

  /// No description provided for @emailProviderNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Cannot connect to {provider} for {address}.'**
  String emailProviderNotConnected(String provider, String address);

  /// No description provided for @emailProviderConnectionError.
  ///
  /// In en, this message translates to:
  /// **'There is a connection problem with {provider} for {address}.'**
  String emailProviderConnectionError(String provider, String address);

  /// No description provided for @emailProviderSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in again to {provider} for {address} in email account settings.'**
  String emailProviderSignInRequired(String provider, String address);

  /// No description provided for @emailAccountFailure.
  ///
  /// In en, this message translates to:
  /// **'{provider} ({address}): {message}'**
  String emailAccountFailure(String provider, String address, String message);

  /// No description provided for @shareIntentTextTooLong.
  ///
  /// In en, this message translates to:
  /// **'The shared text is too long. Select less text and share it again.'**
  String get shareIntentTextTooLong;

  /// No description provided for @shareIntentInvalidText.
  ///
  /// In en, this message translates to:
  /// **'The shared text contains unsupported characters. Share it again from the original app.'**
  String get shareIntentInvalidText;

  /// No description provided for @shareIntentTooManyAttachments.
  ///
  /// In en, this message translates to:
  /// **'You can share up to {count} attachments at once. Select fewer files and try again.'**
  String shareIntentTooManyAttachments(int count);

  /// No description provided for @shareIntentAttachmentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'One or more shared attachments could not be read. Share the files again from the original app.'**
  String get shareIntentAttachmentUnavailable;

  /// No description provided for @shareIntentPreparationFailed.
  ///
  /// In en, this message translates to:
  /// **'This share could not be opened. Try sharing it again from the original app.'**
  String get shareIntentPreparationFailed;

  /// No description provided for @designPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Design preview'**
  String get designPreviewTitle;

  /// No description provided for @designPreviewDescription.
  ///
  /// In en, this message translates to:
  /// **'Compare the refined interface with the current design on this device.'**
  String get designPreviewDescription;

  /// No description provided for @designPreviewRefined.
  ///
  /// In en, this message translates to:
  /// **'Refined UI'**
  String get designPreviewRefined;

  /// No description provided for @chatAddSubject.
  ///
  /// In en, this message translates to:
  /// **'Add subject'**
  String get chatAddSubject;

  /// No description provided for @chatHideSubject.
  ///
  /// In en, this message translates to:
  /// **'Hide subject'**
  String get chatHideSubject;

  /// No description provided for @recoverySendCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Send recovery code'**
  String get recoverySendCodeAction;

  /// No description provided for @recoveryVerifyCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Verify code'**
  String get recoveryVerifyCodeAction;

  /// No description provided for @recoveryResetPasswordAction.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get recoveryResetPasswordAction;

  /// No description provided for @attachmentVideoBack.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get attachmentVideoBack;

  /// No description provided for @attachmentVideoForward.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get attachmentVideoForward;

  /// No description provided for @draftAttachmentCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1 {1 attachment} other {{count} attachments}}'**
  String draftAttachmentCount(int count);

  /// No description provided for @toastExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand notification'**
  String get toastExpand;

  /// No description provided for @toastCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse notification'**
  String get toastCollapse;

  /// Position within the stack of feedback notifications. Stacked notifications pause their expiry while the user browses.
  ///
  /// In en, this message translates to:
  /// **'{position} of {count}'**
  String toastStackPosition(int position, int count);

  /// No description provided for @messageErrorOmemoTooManyDevices.
  ///
  /// In en, this message translates to:
  /// **'Encryption stopped because an account lists more than {limit} devices. The account owner needs to remove unused devices before you retry.'**
  String messageErrorOmemoTooManyDevices(int limit);

  /// No description provided for @messageErrorOmemoPreparationTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Encryption setup timed out. Try again.'**
  String get messageErrorOmemoPreparationTimedOut;

  /// No description provided for @notificationsPermissionDescription.
  ///
  /// In en, this message translates to:
  /// **'Allow message notifications on this device.'**
  String get notificationsPermissionDescription;

  /// No description provided for @notificationsRestartAcknowledgement.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get notificationsRestartAcknowledgement;

  /// No description provided for @meetingRequestResponsesDescription.
  ///
  /// In en, this message translates to:
  /// **'Invitations are sent either way.'**
  String get meetingRequestResponsesDescription;

  /// No description provided for @settingsAttachmentDownloadDefaultsDescription.
  ///
  /// In en, this message translates to:
  /// **'These are the default attachment-download preferences. Individual chats can override them.'**
  String get settingsAttachmentDownloadDefaultsDescription;

  /// No description provided for @attachmentCalendarShowSource.
  ///
  /// In en, this message translates to:
  /// **'Show calendar source (.ics)'**
  String get attachmentCalendarShowSource;

  /// No description provided for @attachmentCalendarHideSource.
  ///
  /// In en, this message translates to:
  /// **'Hide calendar source'**
  String get attachmentCalendarHideSource;

  /// No description provided for @accountWebsitePlansAction.
  ///
  /// In en, this message translates to:
  /// **'View plans'**
  String get accountWebsitePlansAction;

  /// No description provided for @accountWebsiteBillingAction.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription on website'**
  String get accountWebsiteBillingAction;

  /// No description provided for @settingsAllowOfflineAccess.
  ///
  /// In en, this message translates to:
  /// **'Allow offline login'**
  String get settingsAllowOfflineAccess;

  /// No description provided for @settingsAllowOfflineAccessDescription.
  ///
  /// In en, this message translates to:
  /// **'Only allow offline login on devices you trust.'**
  String get settingsAllowOfflineAccessDescription;

  /// No description provided for @settingsOfflineAccessRequiresRememberMe.
  ///
  /// In en, this message translates to:
  /// **'Requires Remember me.'**
  String get settingsOfflineAccessRequiresRememberMe;

  /// No description provided for @settingsOfflineAccessUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Saved login is unavailable on this device.'**
  String get settingsOfflineAccessUnavailable;

  /// No description provided for @chatsFavoriteAdded.
  ///
  /// In en, this message translates to:
  /// **'Added to favorites'**
  String get chatsFavoriteAdded;

  /// No description provided for @chatsFavoriteRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from favorites'**
  String get chatsFavoriteRemoved;

  /// No description provided for @meetingInvitationTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Invitation time: {time} ({zone})'**
  String meetingInvitationTimeLabel(String time, String zone);

  /// No description provided for @unknownSenderTitle.
  ///
  /// In en, this message translates to:
  /// **'Unknown sender'**
  String get unknownSenderTitle;

  /// No description provided for @messageRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Unknown senders'**
  String get messageRequestsTitle;

  /// No description provided for @messageRequestsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No unknown senders'**
  String get messageRequestsEmpty;

  /// No description provided for @messageRequestMoveToRequests.
  ///
  /// In en, this message translates to:
  /// **'Move to Unknown senders'**
  String get messageRequestMoveToRequests;

  /// No description provided for @messageRequestUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update this message request.'**
  String get messageRequestUpdateFailed;

  /// No description provided for @settingsUnknownSendersChats.
  ///
  /// In en, this message translates to:
  /// **'Show unknown senders in the inbox'**
  String get settingsUnknownSendersChats;

  /// No description provided for @settingsUnknownSendersChatsDescription.
  ///
  /// In en, this message translates to:
  /// **'When off, messages go to {destination}.'**
  String settingsUnknownSendersChatsDescription(String destination);

  /// No description provided for @messageRequestsWithCount.
  ///
  /// In en, this message translates to:
  /// **'Unknown senders ({count})'**
  String messageRequestsWithCount(int count);

  /// No description provided for @providerSpamNotSpam.
  ///
  /// In en, this message translates to:
  /// **'Not spam'**
  String get providerSpamNotSpam;

  /// No description provided for @providerSpamPreview.
  ///
  /// In en, this message translates to:
  /// **'Read message'**
  String get providerSpamPreview;

  /// No description provided for @providerSpamHide.
  ///
  /// In en, this message translates to:
  /// **'Hide message'**
  String get providerSpamHide;

  /// No description provided for @providerSpamMoveQueued.
  ///
  /// In en, this message translates to:
  /// **'Move queued. Waiting for mailbox sync.'**
  String get providerSpamMoveQueued;

  /// No description provided for @providerSpamMoveFailed.
  ///
  /// In en, this message translates to:
  /// **'The move could not finish during mailbox sync. It is still queued.'**
  String get providerSpamMoveFailed;

  /// No description provided for @providerSpamMoveUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This email or its Spam folder is unavailable. Reconnect the mailbox in Settings, then try again.'**
  String get providerSpamMoveUnavailable;

  /// No description provided for @providerSpamMoveToSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get providerSpamMoveToSpam;

  /// No description provided for @spamSourceAxichat.
  ///
  /// In en, this message translates to:
  /// **'Axichat sender filter'**
  String get spamSourceAxichat;

  /// No description provided for @spamSourceProvider.
  ///
  /// In en, this message translates to:
  /// **'In your provider’s Spam/Junk folder'**
  String get spamSourceProvider;

  /// No description provided for @hostedAccessAllowed.
  ///
  /// In en, this message translates to:
  /// **'External email sending enabled'**
  String get hostedAccessAllowed;

  /// No description provided for @hostedAccessIncluded.
  ///
  /// In en, this message translates to:
  /// **'External sending is included at no charge'**
  String get hostedAccessIncluded;

  /// No description provided for @hostedAccessRestricted.
  ///
  /// In en, this message translates to:
  /// **'External email sending unavailable on this account'**
  String get hostedAccessRestricted;

  /// No description provided for @hostedAccessUnknown.
  ///
  /// In en, this message translates to:
  /// **'Sending access has not been confirmed'**
  String get hostedAccessUnknown;

  /// No description provided for @hostedAccessSelfHosted.
  ///
  /// In en, this message translates to:
  /// **'All client features enabled'**
  String get hostedAccessSelfHosted;

  /// No description provided for @hostedAccessRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh access'**
  String get hostedAccessRefresh;

  /// No description provided for @hostedAccessCredentialsRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your axi.im account password to check sending access. External email provider passwords are not needed.'**
  String get hostedAccessCredentialsRequired;

  /// No description provided for @hostedAccessAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'The account password was not accepted. Your chat session remains signed in.'**
  String get hostedAccessAuthenticationFailed;

  /// No description provided for @hostedAccessInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'Sending access could not be checked because the billing response was invalid. Try refreshing again.'**
  String get hostedAccessInvalidResponse;

  /// No description provided for @hostedAccessBillingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The Axichat server can’t check sending access right now.'**
  String get hostedAccessBillingUnavailable;

  /// No description provided for @hostedAccessRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many access checks. Wait before refreshing again.'**
  String get hostedAccessRateLimited;

  /// No description provided for @hostedAccessTemporaryFailure.
  ///
  /// In en, this message translates to:
  /// **'Sending access could not be checked. Try again when connected to Axichat.'**
  String get hostedAccessTemporaryFailure;

  /// No description provided for @hostedAccessSyncPending.
  ///
  /// In en, this message translates to:
  /// **'The billing provider has not finished updating this account. We will check again shortly.'**
  String get hostedAccessSyncPending;

  /// No description provided for @hostedAccessMailPassword.
  ///
  /// In en, this message translates to:
  /// **'axi.im mail password'**
  String get hostedAccessMailPassword;

  /// No description provided for @hostedAccessXmppPassword.
  ///
  /// In en, this message translates to:
  /// **'axi.im chat password (only if different)'**
  String get hostedAccessXmppPassword;

  /// No description provided for @chatActionReplyAll.
  ///
  /// In en, this message translates to:
  /// **'Reply all'**
  String get chatActionReplyAll;

  /// No description provided for @chatReplyAllUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Reply recipients could not be read. Try again when the original email is available.'**
  String get chatReplyAllUnavailable;

  /// No description provided for @hostedAccountDeletionSubscriptionNotice.
  ///
  /// In en, this message translates to:
  /// **'Deleting your Axichat account does not cancel a separate Stripe subscription. Manage that subscription separately on the website. Account deletion does not require billing to be available.'**
  String get hostedAccountDeletionSubscriptionNotice;

  /// No description provided for @unknownSendersViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get unknownSendersViewAll;

  /// No description provided for @unknownSendersDescription.
  ///
  /// In en, this message translates to:
  /// **'Review conversations before adding them to your inbox.'**
  String get unknownSendersDescription;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No results found.'**
  String get searchNoMatches;

  /// No description provided for @chatMarkSenderSpam.
  ///
  /// In en, this message translates to:
  /// **'Mark sender as spam'**
  String get chatMarkSenderSpam;

  /// No description provided for @unknownSenderPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Move to inbox or reply to accept. Your privacy settings apply.'**
  String get unknownSenderPrivacy;

  /// No description provided for @emailReaderContentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The original email is unavailable on this device. Reconnect this mailbox or open the email in your mail provider.'**
  String get emailReaderContentUnavailable;

  /// No description provided for @emailReaderDownloadRequired.
  ///
  /// In en, this message translates to:
  /// **'Download the email to read its contents.'**
  String get emailReaderDownloadRequired;

  /// No description provided for @searchClear.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClear;

  /// No description provided for @checkSendingAccess.
  ///
  /// In en, this message translates to:
  /// **'Check email sending'**
  String get checkSendingAccess;

  /// No description provided for @manageSendingAccess.
  ///
  /// In en, this message translates to:
  /// **'Email sending'**
  String get manageSendingAccess;

  /// No description provided for @unknownSenderReplyNotice.
  ///
  /// In en, this message translates to:
  /// **'Replying also moves this conversation to your inbox.'**
  String get unknownSenderReplyNotice;

  /// No description provided for @spamNotSpamAxichat.
  ///
  /// In en, this message translates to:
  /// **'Not spam in Axichat'**
  String get spamNotSpamAxichat;

  /// No description provided for @spamRestoreAxichatDescription.
  ///
  /// In en, this message translates to:
  /// **'Stops filtering this sender for your main account. Provider Spam/Junk is unchanged.'**
  String get spamRestoreAxichatDescription;

  /// No description provided for @spamFilterSenderDescription.
  ///
  /// In en, this message translates to:
  /// **'Filters this sender for your main account in Axichat. Provider folders are unchanged.'**
  String get spamFilterSenderDescription;

  /// No description provided for @commonActionInProgress.
  ///
  /// In en, this message translates to:
  /// **'Please wait for the current action to finish.'**
  String get commonActionInProgress;

  /// No description provided for @commonActionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This action is unavailable right now.'**
  String get commonActionUnavailable;

  /// No description provided for @chatNavigationFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t change chats. Try again.'**
  String get chatNavigationFailed;

  /// No description provided for @emailAddressedTo.
  ///
  /// In en, this message translates to:
  /// **'Addressed to'**
  String get emailAddressedTo;

  /// No description provided for @emailAddressedToValue.
  ///
  /// In en, this message translates to:
  /// **'Addressed to: {address}'**
  String emailAddressedToValue(String address);

  /// No description provided for @emailRecipientSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Email address or +tag'**
  String get emailRecipientSearchPlaceholder;

  /// No description provided for @emailRecipientFindExact.
  ///
  /// In en, this message translates to:
  /// **'Find messages addressed to {address}'**
  String emailRecipientFindExact(String address);

  /// No description provided for @emailRecipientNoSuggestions.
  ///
  /// In en, this message translates to:
  /// **'No matching addresses in downloaded mail. Enter a full email address to search.'**
  String get emailRecipientNoSuggestions;

  /// No description provided for @emailRecipientRules.
  ///
  /// In en, this message translates to:
  /// **'Rules'**
  String get emailRecipientRules;

  /// No description provided for @emailRecipientRuleCreate.
  ///
  /// In en, this message translates to:
  /// **'Create folder rule…'**
  String get emailRecipientRuleCreate;

  /// No description provided for @emailRecipientRuleEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit folder rule'**
  String get emailRecipientRuleEdit;

  /// No description provided for @emailRecipientRuleScope.
  ///
  /// In en, this message translates to:
  /// **'Matching incoming emails appear in this folder and stay in their conversations.'**
  String get emailRecipientRuleScope;

  /// No description provided for @emailRecipientRulesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No folder rules yet.'**
  String get emailRecipientRulesEmpty;

  /// No description provided for @emailRecipientRuleDestination.
  ///
  /// In en, this message translates to:
  /// **'Folder: {folder}'**
  String emailRecipientRuleDestination(String folder);

  /// No description provided for @emailRecipientRuleDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get emailRecipientRuleDisabled;

  /// No description provided for @emailRecipientMailboxUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Receiving mailbox is no longer configured.'**
  String get emailRecipientMailboxUnavailable;

  /// No description provided for @emailRecipientMailbox.
  ///
  /// In en, this message translates to:
  /// **'Receiving mailbox'**
  String get emailRecipientMailbox;

  /// No description provided for @emailRecipientMailboxChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a mailbox'**
  String get emailRecipientMailboxChoose;

  /// No description provided for @emailRecipientExactAddress.
  ///
  /// In en, this message translates to:
  /// **'Full recipient email address'**
  String get emailRecipientExactAddress;

  /// No description provided for @emailRecipientFolderChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder'**
  String get emailRecipientFolderChoose;

  /// No description provided for @emailRecipientRuleEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get emailRecipientRuleEnabled;

  /// No description provided for @emailRecipientRuleSummary.
  ///
  /// In en, this message translates to:
  /// **'Show mail matching {address} in {folder}.'**
  String emailRecipientRuleSummary(String address, String folder);

  /// No description provided for @emailRecipientRuleSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this rule. Check the address, receiving mailbox, and folder, then try again.'**
  String get emailRecipientRuleSaveFailed;

  /// No description provided for @emailRecipientFolderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Folder is unavailable'**
  String get emailRecipientFolderUnavailable;

  /// No description provided for @emailRecipientFindMessages.
  ///
  /// In en, this message translates to:
  /// **'Find messages'**
  String get emailRecipientFindMessages;

  /// No description provided for @emailRecipientTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get emailRecipientTo;

  /// No description provided for @emailFolderRuleHeader.
  ///
  /// In en, this message translates to:
  /// **'Match address in'**
  String get emailFolderRuleHeader;

  /// No description provided for @emailRecipientRuleAddress.
  ///
  /// In en, this message translates to:
  /// **'To or Cc'**
  String get emailRecipientRuleAddress;

  /// No description provided for @emailRecipientCc.
  ///
  /// In en, this message translates to:
  /// **'Cc'**
  String get emailRecipientCc;

  /// No description provided for @folderLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get folderLoadMore;

  /// No description provided for @folderLoadMessagesFailed.
  ///
  /// In en, this message translates to:
  /// **'Messages could not be loaded. Try again.'**
  String get folderLoadMessagesFailed;

  /// No description provided for @chatPinRetention.
  ///
  /// In en, this message translates to:
  /// **'Pins last 31 days'**
  String get chatPinRetention;

  /// No description provided for @draftHistoryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading older drafts…'**
  String get draftHistoryLoading;

  /// No description provided for @draftHistoryLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more drafts'**
  String get draftHistoryLoadMore;

  /// No description provided for @draftHistoryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry loading older drafts'**
  String get draftHistoryRetry;

  /// No description provided for @draftSentStatusNotSynced.
  ///
  /// In en, this message translates to:
  /// **'Sent status couldn’t sync'**
  String get draftSentStatusNotSynced;

  /// No description provided for @folderLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading more messages…'**
  String get folderLoadingMore;

  /// No description provided for @folderSearchOlder.
  ///
  /// In en, this message translates to:
  /// **'Search older'**
  String get folderSearchOlder;

  /// No description provided for @chatMessageNoTextPreview.
  ///
  /// In en, this message translates to:
  /// **'No text preview'**
  String get chatMessageNoTextPreview;

  /// No description provided for @historyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Email history'**
  String get historyEmailTitle;

  /// No description provided for @historyOlderAvailable.
  ///
  /// In en, this message translates to:
  /// **'More history available'**
  String get historyOlderAvailable;

  /// No description provided for @historyOlderExhausted.
  ///
  /// In en, this message translates to:
  /// **'No older messages remain'**
  String get historyOlderExhausted;

  /// No description provided for @historyOlderUnknown.
  ///
  /// In en, this message translates to:
  /// **'Remaining history unknown'**
  String get historyOlderUnknown;

  /// No description provided for @historyCheckingEmail.
  ///
  /// In en, this message translates to:
  /// **'Checking email history'**
  String get historyCheckingEmail;

  /// No description provided for @historyImportingEmail.
  ///
  /// In en, this message translates to:
  /// **'Importing email'**
  String get historyImportingEmail;

  /// No description provided for @emailSentAs.
  ///
  /// In en, this message translates to:
  /// **'Sent as'**
  String get emailSentAs;

  /// No description provided for @emailRecipientRuleNoMailbox.
  ///
  /// In en, this message translates to:
  /// **'Connect an email account to create a rule.'**
  String get emailRecipientRuleNoMailbox;

  /// No description provided for @emailRecipientRuleConditions.
  ///
  /// In en, this message translates to:
  /// **'Fill in one or both fields. Each filled field must match at least one address.'**
  String get emailRecipientRuleConditions;

  /// No description provided for @emailRecipientRuleRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get emailRecipientRuleRequired;

  /// No description provided for @emailRecipientRuleAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Email address or tag'**
  String get emailRecipientRuleAddressHint;

  /// No description provided for @emailRecipientRuleExampleTag.
  ///
  /// In en, this message translates to:
  /// **'shopping'**
  String get emailRecipientRuleExampleTag;

  /// No description provided for @emailRecipientRuleExampleAddress.
  ///
  /// In en, this message translates to:
  /// **'alice+shopping@axi.im'**
  String get emailRecipientRuleExampleAddress;

  /// No description provided for @emailRecipientRuleSubaddressHelp.
  ///
  /// In en, this message translates to:
  /// **'Type {tag} or +{tag} to match {example}.'**
  String emailRecipientRuleSubaddressHelp(String tag, String example);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'es', 'fr', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.countryCode) {
          case 'HK':
            return AppLocalizationsZhHk();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
