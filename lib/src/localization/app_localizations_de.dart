// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get emailSenderImagePreferenceSaveFailed =>
      'Die Bildeinstellung für diesen Absender konnte nicht gespeichert werden.';

  @override
  String get syncedSettingOffline =>
      'Verbinde dieses Konto erneut, um diese Einstellung zu ändern.';

  @override
  String get syncedContactOffline =>
      'Verbinde dieses Konto erneut, um Kontakte zu bearbeiten.';

  @override
  String get emailExternalImagesHidden => 'Externe Bilder sind ausgeblendet';

  @override
  String get emailShowImagesOnce => 'Einmal anzeigen';

  @override
  String get emailAlwaysShowSenderImages =>
      'Für diesen Absender immer anzeigen';

  @override
  String get attachmentUseDefaults => 'Standard verwenden';

  @override
  String get attachmentDocumentsLabel => 'Dokumente';

  @override
  String get attachmentArchivesLabel => 'Archive';

  @override
  String attachmentDefaultTypes(String types) {
    return 'Standard-Dateitypen: $types';
  }

  @override
  String get attachmentNoAutoDownloads => 'Keine automatischen Downloads';

  @override
  String get attachmentRequestRestriction =>
      'Verschiebe diese Unterhaltung in den Posteingang, um Anhänge herunterzuladen.';

  @override
  String get attachmentSpamRestriction =>
      'Anhänge sind im Spam nicht verfügbar.';

  @override
  String get attachmentBlockRestriction =>
      'Hebe die Sperre dieser Unterhaltung auf, um Anhänge herunterzuladen.';

  @override
  String get attachmentImagesInChatsHint =>
      'Bilder im Posteingang automatisch herunterladen, auch von neuen Absendern.';

  @override
  String get recipientProtocolConflict =>
      'Entferne diesen Empfänger, bevor du eine andere Versandart wählst.';

  @override
  String get recipientsPreferEmail => 'E-Mail bevorzugen';

  @override
  String get recipientsPreferXmpp => 'XMPP bevorzugen';

  @override
  String get recipientProtocolFixed =>
      'Diese Unterhaltung verwendet bereits eine andere Versandart.';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return '$address kann über $protocol nicht blockiert werden.';
  }

  @override
  String get blocklistBlockOn => 'Blockieren für';

  @override
  String get blocklistOwnXmppAddress =>
      'Du kannst deine eigene XMPP-Adresse in diesem Konto nicht blockieren.';

  @override
  String get blocklistAllMyAccounts => 'Alle meine Konten';

  @override
  String get blocklistAddresses => 'Adressen';

  @override
  String get historySentLabel => 'Gesendet';

  @override
  String historyChecked(int n) {
    return '$n geprüft';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '$n/$total geprüft';
  }

  @override
  String get historyProviderSentFolder =>
      'Vom Anbieter als Gesendet gekennzeichnet';

  @override
  String get historyFolderListHelp => 'Welche Ordner werden angezeigt?';

  @override
  String get historyCountHelp => 'Warum unterscheiden sich die Zahlen?';

  @override
  String get historySkippedHelp =>
      'Diese E-Mails wurden keinem Chat hinzugefügt. Gründe können unlesbare Inhalte, nicht zuordenbare Adressen oder eine noch zu bestätigende Absenderadresse sein.';

  @override
  String historyStoredCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Nachrichten auf diesem Gerät',
      one: '1 Nachricht auf diesem Gerät',
      zero: 'Noch keine Nachrichten auf diesem Gerät',
    );
    return '$_temp0';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return 'Aktueller Ordner für gesendete E-Mails: $folder';
  }

  @override
  String get historyUseFolder => 'Diesen Ordner verwenden';

  @override
  String get historyFolderOptions =>
      'Der Posteingang wird separat importiert. Die Liste zeigt andere lesbare Ordner außer den als Papierkorb, Spam, Entwürfe, Alle E-Mails oder Markiert gekennzeichneten. Die anderen Ordner bleiben auf dem Server.';

  @override
  String get historyXmppCheckedHelp =>
      'Das Archiv kann auch Empfangsbestätigungen, Chat-Aktualisierungen und bereits gespeicherte Nachrichten enthalten.';

  @override
  String get historyEmailCheckedHelp =>
      'Bereits auf diesem Gerät gespeicherte Nachrichten werden nicht erneut importiert.';

  @override
  String historyImportedTotal(int n) {
    return '$n importiert';
  }

  @override
  String get historySyncFailed => 'Verlauf konnte nicht synchronisiert werden';

  @override
  String get historyRetry => 'Verlauf erneut importieren';

  @override
  String get historyInboxLabel => 'Posteingang';

  @override
  String get historyNoSentFolder => 'Gesendet-Ordner nicht verfügbar';

  @override
  String get historyReviewAliases => 'Aliasse prüfen';

  @override
  String get historySelectSentFolder => 'Ordner für gesendete E-Mails wählen';

  @override
  String get historySentUnavailable =>
      'Es ist kein Ordner für gesendete E-Mails zum Importieren verfügbar.';

  @override
  String historyConfirmAlias(String address) {
    return '$address als Alias im Verlauf dieses Postfachs verwenden';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return 'Die Domain $domain ist blockiert. Du kannst diese Regel unter Einstellungen → Blockliste verwalten.';
  }

  @override
  String get blocklistManage => 'Blockierungen verwalten';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return 'Die Sperre für $address ($scope) wurde aufgehoben.';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return 'Die Sperre für $address ($scope) wurde aufgehoben. Weiterhin gesperrt auf $remaining.';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => 'Mailingliste';

  @override
  String get homeTabNew => 'Neu';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return 'Gilt für $mailbox.';
  }

  @override
  String get emailGlobalBlockManagement =>
      'Dieser Absender ist in allen E-Mail-Konten blockiert. Verwalte die Regel unter Einstellungen → Blockierliste.';

  @override
  String get blocklistChooseTarget => 'Konto zum Blockieren auswählen';

  @override
  String get blocklistSaveFailed =>
      'Der Server hat die Änderung übernommen. Die Blockierliste konnte auf diesem Gerät nicht gespeichert werden.';

  @override
  String get emailBlockAllAccountsDescription =>
      'Gilt für diesen Absender in allen deinen E-Mail-Konten in Axichat.';

  @override
  String get emailBlockRuleChanged =>
      'Die gespeicherte Blockiereinstellung wurde geändert.';

  @override
  String get emailBlockProjectionPending =>
      'In Axichat gespeichert. Die Postfachänderungen warten auf die Synchronisierung.';

  @override
  String get spamSourceProviderShort => 'Spam beim Anbieter';

  @override
  String get spamSourceAxichatShort => 'Axichat-Spamregel';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count Absenderkonten';
  }

  @override
  String get draftSendingAccountUnselected => 'Absenderkonto nicht ausgewählt';

  @override
  String get senderNotSaved => 'Nicht in deinen Kontakten';

  @override
  String get senderSaved => 'In Kontakten gespeichert';

  @override
  String get senderInChats => 'Im Posteingang';

  @override
  String get senderActionUnavailable =>
      'Diese Aktion ist für dieses Konto nicht verfügbar.';

  @override
  String get senderContactRequired =>
      'Entferne diesen Kontakt, bevor du die Unterhaltung zu unbekannten Absendern verschiebst.';

  @override
  String get senderContactUpdateFailed =>
      'Der Kontakt konnte nicht aktualisiert werden.';

  @override
  String get providerSpamMovedToInbox =>
      'In den Posteingang des Postfachs verschoben.';

  @override
  String get providerSpamMovedToSpam =>
      'In den Spam-/Junk-Ordner des Postfachs verschoben.';

  @override
  String get spamProviderStillFiltered =>
      'Diese Unterhaltung wird weiterhin in Axichat gefiltert.';

  @override
  String messageRequestsSummary(int conversations, int unread) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations Unterhaltungen',
      one: '1 Unterhaltung',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unread,
      locale: localeName,
      other: '$unread ungelesene Nachrichten',
      one: '1 ungelesene Nachricht',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get chatAxichatInviteAddCompact => 'Axichat-Einladung hinzufügen';

  @override
  String get conversationAccountXmppOnly => 'Nur XMPP';

  @override
  String get recipientTransportsMixed => 'Gemischt';

  @override
  String get recipientModeConflict =>
      'Verschiebe oder entferne zuerst die Empfänger im anderen Abschnitt.';

  @override
  String recipientMoveToTransport(String transport) {
    return 'Zu $transport verschieben';
  }

  @override
  String get noSendingAccountForRecipients =>
      'Kein Konto kann alle Empfänger erreichen.';

  @override
  String get conversationAccountEmailOnly => 'Nur E-Mail';

  @override
  String get conversationAccountMixedTransports =>
      'Gemischte Empfänger nicht unterstützt';

  @override
  String get conversationAccountDisabled => 'In Einstellungen deaktiviert';

  @override
  String get conversationAccountSignInRequired => 'Erneut anmelden';

  @override
  String get conversationAccountAccessUnknown =>
      'Die Berechtigung zum E-Mail-Versand konnte nicht bestätigt werden';

  @override
  String get conversationAccountPlanRestricted =>
      'Keine Berechtigung für den externen Versand';

  @override
  String get conversationAccountCurrent => 'Aktuell';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return '$chatTitle aus der Chatliste entfernen? Nachrichten bleiben erhalten, sofern du sie nicht ebenfalls löschst.';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '# Chats aus der Chatliste entfernen? Nachrichten bleiben erhalten, sofern du sie nicht ebenfalls löschst.',
      one:
          '1 Chat aus der Chatliste entfernen? Nachrichten bleiben erhalten, sofern du sie nicht ebenfalls löschst.',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => 'Versandberechtigung';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => 'Nicht verfügbar';

  @override
  String get settingsSubscriptionManagement =>
      'Verwalte dein Abonnement auf axi.chat.';

  @override
  String get chatSettingsChattingWith => 'Im Chat mit';

  @override
  String get chatSettingsSendingFrom => 'Senden über';

  @override
  String get linkedAccountsPushNotice =>
      'Benachrichtigungen verbundener Konten hängen davon ab, dass dieses Gerät nach neuen Nachrichten sucht.';

  @override
  String get meetingConferenceLabel => 'Online-Zugang';

  @override
  String get meetingConferenceLinkLabel => 'Video- oder Anruflink';

  @override
  String get meetingJoinConference => 'Am Meeting teilnehmen';

  @override
  String get meetingDialInLabel => 'Einwahl';

  @override
  String get meetingEventPageLabel => 'Veranstaltungsseite';

  @override
  String get meetingConferenceInvalid =>
      'Gib einen gültigen, vollständigen Anruflink ein.';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return '$chatTitle und die Nachrichten nur von diesem Gerät löschen?';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Chats und ihre Nachrichten nur von diesem Gerät löschen?',
      one: '1 Chat und seine Nachrichten nur von diesem Gerät löschen?',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => 'Erledigte Aufgaben ausgeblendet.';

  @override
  String get calendarCompletedTasksShown => 'Erledigte Aufgaben eingeblendet.';

  @override
  String get calendarNothingToUndo => 'Keine Änderungen zum Rückgängigmachen.';

  @override
  String get calendarNothingToRedo => 'Keine Änderungen zum Wiederholen.';

  @override
  String get calendarAlreadyOnToday =>
      'Der Kalender zeigt bereits den heutigen Tag.';

  @override
  String get chatDeleteForMe => 'Auf diesem Gerät löschen';

  @override
  String get chatDeleteForMeConfirm =>
      'Diese Nachricht von diesem Gerät löschen? Auf deinen anderen Geräten bleibt sie erhalten.';

  @override
  String get chatDeleteEmail => 'E-Mail löschen';

  @override
  String get chatMailboxDeletionUnavailable =>
      'Die Kopie dieser E-Mail im Postfach konnte nicht eindeutig bestimmt werden.';

  @override
  String get chatDeleteEmailConfirm =>
      'Diese E-Mail von diesem Gerät und aus deinem Postfach löschen? Heruntergeladene Kopien auf anderen Geräten können erhalten bleiben.';

  @override
  String get chatDeletionSuccess => 'Nachricht gelöscht.';

  @override
  String get chatDeletionFailed =>
      'Die Nachricht konnte nicht gelöscht werden. Versuche es erneut.';

  @override
  String get notificationChannelTransfers => 'Übertragungen';

  @override
  String get calendarPriorityLabel => 'Priorität';

  @override
  String get keyboardShortcutNextControl => 'Nächstes Steuerelement';

  @override
  String get keyboardShortcutPreviousControl => 'Vorheriges Steuerelement';

  @override
  String get keyboardShortcutNextRegion => 'Nächster Abschnitt';

  @override
  String get keyboardShortcutPreviousRegion => 'Vorheriger Abschnitt';

  @override
  String get keyboardShortcutMoveWithinList => 'In Listen und Menüs navigieren';

  @override
  String get keyboardShortcutCloseSurface => 'Menü oder Dialog schließen';

  @override
  String get keyboardShortcutAddRecipient => 'Empfänger hinzufügen';

  @override
  String get chatAxichatInviteAction => 'Zu Axichat einladen';

  @override
  String get chatAxichatInvitePrompt => 'Zu Axichat einladen';

  @override
  String get chatAxichatInviteAdd => 'Einladungstext hinzufügen';

  @override
  String get chatAxichatInviteDismiss => 'Einladungshinweis ausblenden';

  @override
  String chatAxichatInviteBody(String url) {
    return 'Schreib mir auf Axichat: $url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed =>
      'Deine Einladungseinstellung konnte nicht aktualisiert werden. Bitte versuche es erneut.';

  @override
  String get calendarReminderInactiveStart =>
      'Inaktiv, bis eine Startzeit festgelegt ist.';

  @override
  String get calendarReminderInactiveDeadline =>
      'Inaktiv, bis eine Frist festgelegt ist.';

  @override
  String get calendarReminderSelectionInactive =>
      'Erinnerungen bleiben bei Aufgaben ohne die entsprechende Startzeit oder Frist inaktiv.';

  @override
  String get meetingLocalRemindersTitle => 'Deine Erinnerungen';

  @override
  String get meetingReminderSaveFailed =>
      'Deine Erinnerungen konnten nicht gespeichert werden. Versuche es erneut.';

  @override
  String get meetingEndedReadOnly =>
      'Dieses Meeting ist vorbei. Du kannst es nicht mehr ändern.';

  @override
  String get meetingReminderNotSaved =>
      'Deine Änderungen an den Erinnerungen wurden vor Ende des Meetings nicht gespeichert.';

  @override
  String get meetingReviewOutdated =>
      'Die Besprechung wurde während der Prüfung geändert. Prüfe sie vor dem Senden erneut.';

  @override
  String get meetingPreviousSendCompleted =>
      'Vorherige E-Mail zum Versand übergeben';

  @override
  String get meetingPreviousSendFailed => 'Vorheriger Versand: fehlgeschlagen';

  @override
  String get meetingPreviousSendNotAttempted =>
      'Vorheriger Versand: nicht versucht';

  @override
  String get meetingFloatingTimeZoneHint =>
      'Für eine Uhrzeit ohne Zeitzone leer lassen.';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => 'Ablage';

  @override
  String get desktopMenuEdit => 'Bearbeiten';

  @override
  String get desktopMenuView => 'Ansicht';

  @override
  String get desktopMenuWindow => 'Fenster';

  @override
  String get desktopMenuSettings => 'Einstellungen…';

  @override
  String get commonUndo => 'Rückgängig';

  @override
  String get commonRedo => 'Wiederholen';

  @override
  String get homeTabChats => 'Unterhaltungen';

  @override
  String get homeTabContacts => 'Kontakte';

  @override
  String get homeBottomNavHome => 'Start';

  @override
  String get homeTabDrafts => 'Entwürfe';

  @override
  String get homeTabFolders => 'Ordner';

  @override
  String get homeTabImportant => 'Wichtig';

  @override
  String get homeTabSpam => 'Spamordner';

  @override
  String get homeTabBlocked => 'Blockiert';

  @override
  String get homeFoldersCustomComingSoon =>
      'Benutzerdefinierte Ordner kommen bald';

  @override
  String get folderPickerTitle => 'Zu Ordner hinzufügen';

  @override
  String get folderPickerEmpty =>
      'Erstelle einen Ordner, um diese Nachricht zu speichern.';

  @override
  String get folderPickerAddFailed =>
      'Diese Nachricht konnte nicht zum Ordner hinzugefügt werden.';

  @override
  String get folderPickerUpdateFailed =>
      'Dieser Ordner konnte nicht aktualisiert werden.';

  @override
  String get folderPickerRuleDerived => 'Durch Kontaktregel angewendet';

  @override
  String get folderSystemReceipts => 'Belege';

  @override
  String get folderSystemMarketing => 'Marketing';

  @override
  String get folderSystemNewsletters => 'Newsletter';

  @override
  String get folderCreateTitle => 'Neuer Ordner';

  @override
  String get folderCreateAction => 'Erstellen';

  @override
  String get folderCreateAndAddAction => 'Erstellen und hinzufügen';

  @override
  String get folderCreateFailed =>
      'Dieser Ordner konnte nicht erstellt werden.';

  @override
  String get folderNameLabel => 'Ordnername';

  @override
  String get folderNameEmptyError => 'Ordnernamen eingeben.';

  @override
  String get folderNameReservedError => 'Dieser Ordnername ist reserviert.';

  @override
  String get folderNameDuplicateError =>
      'Ein Ordner mit diesem Namen existiert bereits.';

  @override
  String get folderNameTooLongError =>
      'Ordnernamen dürfen höchstens 128 Byte lang sein.';

  @override
  String get folderMessagesEmpty => 'Noch keine Nachrichten in diesem Ordner';

  @override
  String get folderRemoveMessage => 'Aus Ordner entfernen';

  @override
  String get folderRemoveMessageFailed =>
      'Diese Nachricht konnte nicht aus dem Ordner entfernt werden.';

  @override
  String get contactFolderRuleAction => 'Eingehende Elemente ablegen in...';

  @override
  String get contactFolderRuleMessagesAction =>
      'Eingehende Nachrichten ablegen in...';

  @override
  String get contactFolderRuleEmailsAction =>
      'Eingehende E-Mails ablegen in...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction =>
      'Eingehende Nachrichten und E-Mails ablegen in...';

  @override
  String get contactFolderRuleTitle => 'Eingehende Elemente in Ordner ablegen';

  @override
  String get contactFolderRuleMessagesTitle =>
      'Eingehende Nachrichten in Ordner ablegen';

  @override
  String get contactFolderRuleEmailsTitle =>
      'Eingehende E-Mails in Ordner ablegen';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle =>
      'Eingehende Nachrichten und E-Mails in Ordner ablegen';

  @override
  String get contactFolderRuleClear => 'Regel löschen';

  @override
  String get contactFolderRuleFailed =>
      'Kontakt-Ordner-Regel konnte nicht aktualisiert werden.';

  @override
  String get homeNoModules => 'Keine Module verfügbar';

  @override
  String get homeRailShowMenu => 'Menü anzeigen';

  @override
  String get homeRailHideMenu => 'Menü ausblenden';

  @override
  String get homeSplitResizeLeftPane => 'Größe des linken Bereichs ändern';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return 'Breite des linken Bereichs: $percent %';
  }

  @override
  String get homeRailCalendar => 'Kalender';

  @override
  String get homeSyncTooltip => 'Jetzt synchronisieren';

  @override
  String get homeSearchPlaceholderTabs => 'Tabs durchsuchen';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return '$tab durchsuchen';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder =>
      'Nachrichten auf diesem Gerät suchen';

  @override
  String homeSearchFilterLabel(Object filter) {
    return 'Suchfilter: $filter';
  }

  @override
  String get blocklistFilterAll => 'Alle blockiert';

  @override
  String get draftsFilterAll => 'Alle Entwürfe';

  @override
  String get draftsFilterAttachments => 'Mit Anhängen';

  @override
  String get chatsFilterAll => 'Alle Chats';

  @override
  String get chatsFilterContacts => 'Kontakte';

  @override
  String get chatsFilterNonContacts => 'Nicht-Kontakte';

  @override
  String get chatsFilterXmppOnly => 'Nur XMPP';

  @override
  String get chatsFilterEmailOnly => 'Nur E-Mail';

  @override
  String get chatsFilterHidden => 'Ausgeblendet';

  @override
  String get spamFilterAll => 'Alles Spam';

  @override
  String get spamFilterEmail => 'E-Mail';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => 'Nur Direkt';

  @override
  String get chatFilterAllWithContact => 'Alles mit Kontakt';

  @override
  String get chatSearchMessages => 'Nachrichten durchsuchen';

  @override
  String get chatSearchOnDeviceEmailPlaceholder =>
      'E-Mails auf diesem Gerät suchen';

  @override
  String get chatSearchSortNewestFirst => 'Neueste zuerst';

  @override
  String get chatSearchSortOldestFirst => 'Älteste zuerst';

  @override
  String get chatSearchAnySubject => 'Beliebiger Betreff';

  @override
  String get chatSearchExcludeSubject => 'Betreff ausschließen';

  @override
  String get chatSearchImportantOnly => 'Nur wichtige';

  @override
  String get chatSearchFailed => 'Suche fehlgeschlagen';

  @override
  String get chatSearchInProgress => 'Suche…';

  @override
  String get chatSearchEmptyPrompt => 'Treffer erscheinen unten im Gespräch.';

  @override
  String get chatSearchNoMatches =>
      'Keine Treffer. Filter anpassen oder neu suchen.';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Treffer unten angezeigt.',
      one: '$count Treffer unten angezeigt.',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return 'Importiere den E-Mail-Verlauf unter $location, um ältere E-Mails einzubeziehen.';
  }

  @override
  String filterTooltip(Object label) {
    return 'Suchfilter • $label';
  }

  @override
  String get chatSearchClose => 'Suche schließen';

  @override
  String get chatEmailWebViewTipTitle => 'Vollständige E-Mail anzeigen';

  @override
  String get chatEmailWebViewTipDescription =>
      'Tippe auf die Nachrichtenblase, um die vollständige E-Mail-Ansicht zu öffnen.';

  @override
  String get commonSearch => 'Suchen';

  @override
  String get commonClear => 'Leeren';

  @override
  String get commonCancel => 'Abbrechen';

  @override
  String get commonConnect => 'Verbinden';

  @override
  String get commonSort => 'Sortierung';

  @override
  String get commonFilter => 'Filter';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label: $value';
  }

  @override
  String get spamEmpty => 'Noch kein Spam';

  @override
  String get spamMoveToInbox => 'Kein Spam';

  @override
  String get spamMoveToastTitle => 'Aktualisiert';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat markiert $chatTitle nicht mehr als Spam.';
  }

  @override
  String get chatSpamUpdateFailed =>
      'Spam-Status konnte nicht aktualisiert werden.';

  @override
  String chatSpamSent(Object chatTitle) {
    return '$chatTitle wurde als Spam markiert.';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return 'Der Absenderfilter für $chatTitle wurde entfernt.';
  }

  @override
  String get chatSpamReportedTitle => 'Gemeldet';

  @override
  String get chatSpamRestoredTitle => 'Wiederhergestellt';

  @override
  String get chatMembersLoading => 'Mitglieder werden geladen';

  @override
  String get chatMembersLoadingEllipsis => 'Mitglieder werden geladen…';

  @override
  String get chatAttachmentConfirmTitle => 'Anhang laden?';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return 'Lade nur Anhänge von Absendern, denen du vertraust.\n\nAnhänge von $sender laden?';
  }

  @override
  String get chatAttachmentConfirmButton => 'Laden';

  @override
  String get attachmentGalleryRosterTrustLabel =>
      'Dateien von diesem Benutzer automatisch herunterladen';

  @override
  String get attachmentGalleryRosterTrustHint =>
      'Du kannst das später in den Chat-Einstellungen deaktivieren.';

  @override
  String get attachmentGalleryChatTrustLabel =>
      'Anhänge in diesem Chat immer erlauben';

  @override
  String get attachmentGalleryChatTrustHint =>
      'Du kannst das später in den Chat-Einstellungen deaktivieren.';

  @override
  String get attachmentGalleryRosterErrorTitle =>
      'Kontakt konnte nicht hinzugefügt werden';

  @override
  String get attachmentGalleryRosterErrorMessage =>
      'Diesen Anhang einmal heruntergeladen, aber automatische Downloads sind weiterhin deaktiviert.';

  @override
  String get attachmentGalleryErrorMessage =>
      'Anhänge konnten nicht geladen werden.';

  @override
  String get attachmentGallerySortFilterLabel => 'Sortierung';

  @override
  String get attachmentGalleryTypeFilterLabel => 'Typ';

  @override
  String get attachmentGallerySourceFilterLabel => 'Quelle';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter: $value';
  }

  @override
  String get attachmentGalleryAllLabel => 'Alle';

  @override
  String get attachmentGalleryImagesLabel => 'Bilder';

  @override
  String get attachmentGalleryVideosLabel => 'Videodateien';

  @override
  String get attachmentGalleryFilesLabel => 'Dateien';

  @override
  String get attachmentGallerySentLabel => 'Gesendet';

  @override
  String get attachmentGalleryReceivedLabel => 'Empfangen';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => 'Rasteransicht';

  @override
  String get attachmentGalleryLayoutListLabel => 'Listenansicht';

  @override
  String get attachmentGallerySortNameAscLabel => 'Name A bis Z';

  @override
  String get attachmentGallerySortNameDescLabel => 'Name Z bis A';

  @override
  String get attachmentGallerySortSizeAscLabel => 'Größe klein bis groß';

  @override
  String get attachmentGallerySortSizeDescLabel => 'Größe groß bis klein';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder =>
      'Anhänge auf diesem Gerät suchen';

  @override
  String get chatOpenLinkTitle => 'Externer Link öffnen?';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return 'Diese Adresse öffnen?\n$url\n\nZiel: $host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return 'Prüfe diese Adresse vor dem Öffnen sorgfältig:\n$url\n\nZiel: $host';
  }

  @override
  String get chatOpenLinkConfirm => 'Link öffnen';

  @override
  String chatInvalidLink(Object url) {
    return 'Ungültiger Link: $url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return '$host kann nicht geöffnet werden';
  }

  @override
  String get chatSaveAsDraft => 'Als Entwurf speichern';

  @override
  String get chatDraftUnavailable => 'Entwürfe sind derzeit nicht verfügbar.';

  @override
  String get chatDraftMissingContent =>
      'Füge vor dem Speichern eine Nachricht, einen Betreff oder einen Anhang hinzu.';

  @override
  String get chatDraftSaved => 'In Entwürfe gespeichert.';

  @override
  String get chatDraftSaveFailed =>
      'Entwurf konnte nicht gespeichert werden. Versuche es erneut.';

  @override
  String get chatInvitePermissionDenied =>
      'Du hast keine Berechtigung, Nutzer in diesen Raum einzuladen.';

  @override
  String get chatInviteDomainRestricted =>
      'Einladungen sind auf die Domain deines Kontos beschränkt.';

  @override
  String get chatInviteAlreadyMember => 'Nutzer ist bereits Mitglied.';

  @override
  String get chatInviteSent => 'Einladung gesendet.';

  @override
  String get chatInviteSendFailed => 'Einladung konnte nicht gesendet werden.';

  @override
  String get chatInviteRevoked => 'Einladung widerrufen';

  @override
  String get chatInviteRevokeFailed =>
      'Einladung konnte nicht widerrufen werden.';

  @override
  String get chatInviteJoinSuccess => 'Raum beigetreten.';

  @override
  String get chatInviteJoinFailed => 'Beitritt zum Raum fehlgeschlagen.';

  @override
  String get chatNicknameUpdated => 'Spitzname aktualisiert.';

  @override
  String get chatNicknameUpdateFailed =>
      'Spitzname konnte nicht geändert werden.';

  @override
  String get chatLeaveRoomFailed => 'Raum konnte nicht verlassen werden.';

  @override
  String get chatDestroyRoomFailed => 'Raum konnte nicht gelöscht werden.';

  @override
  String get chatRoomAvatarPermissionDenied =>
      'Du hast keine Berechtigung, den Raum-Avatar zu aktualisieren.';

  @override
  String get chatRoomAvatarUpdated => 'Raum-Avatar aktualisiert.';

  @override
  String get chatRoomAvatarUpdateFailed =>
      'Raum-Avatar konnte nicht aktualisiert werden.';

  @override
  String get chatPinPermissionDenied =>
      'Du hast keine Berechtigung, Nachrichten in diesem Raum anzuheften.';

  @override
  String get chatMessageSentAgain => 'Nachricht erneut gesendet.';

  @override
  String get chatMessageForwarded => 'Nachricht weitergeleitet.';

  @override
  String get chatMessageForwardFailed =>
      'Nachricht konnte nicht weitergeleitet werden.';

  @override
  String get chatMessageAddedToFolder => 'Nachricht zum Ordner hinzugefügt.';

  @override
  String get chatMessageAddToFolderFailed =>
      'Nachricht konnte nicht zum Ordner hinzugefügt werden.';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return '$action für $nickname angefordert.';
  }

  @override
  String get chatModerationFailed =>
      'Diese Aktion konnte nicht abgeschlossen werden. Prüfe Berechtigungen oder Verbindung.';

  @override
  String get chatAttachmentInaccessible =>
      'Die ausgewählte Datei ist nicht zugänglich.';

  @override
  String get chatAttachmentFailed => 'Datei konnte nicht angehängt werden.';

  @override
  String get chatAttachmentView => 'Ansehen';

  @override
  String get chatAttachmentRetry => 'Upload wiederholen';

  @override
  String get chatAttachmentRemove => 'Anhang entfernen';

  @override
  String get commonClose => 'Schließen';

  @override
  String get toastWhoopsTitle => 'Hoppla';

  @override
  String get toastHeadsUpTitle => 'Achtung';

  @override
  String get toastAllSetTitle => 'Alles erledigt';

  @override
  String get chatRoomMembers => 'Raumteilnehmer';

  @override
  String get chatCloseSettings => 'Einstellungen schließen';

  @override
  String get chatSettings => 'Chat-Einstellungen';

  @override
  String get chatEmptySearch => 'Keine Treffer';

  @override
  String get chatEmptyMessages => 'Keine Nachrichten';

  @override
  String get chatNoMessagePreview => 'Keine Nachrichtenvorschau';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      'Das Laden der E-Mails dauert länger als üblich. Prüfe deine Verbindung. Falls ältere E-Mails fehlen, wähle E-Mail-Verlauf importieren unter Einstellungen → Daten.';

  @override
  String get chatComposerEmailHint => 'E-Mail-Nachricht senden';

  @override
  String get chatComposerEmailWatermark => 'Gesendet von Axichat';

  @override
  String get chatComposerDropFiles => 'Dateien ablegen';

  @override
  String get chatTransportChoiceTitle => 'Sendeart wählen';

  @override
  String chatTransportChoiceMessage(Object address) {
    return 'Wie möchtest du an $address senden?';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => 'Nachricht senden';

  @override
  String chatComposerFromHint(Object address) {
    return 'Senden von $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle =>
      'Neue Nachricht beginnen?';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      'Diese Antwort kann beim Senden über das ausgewählte Konto nicht zuverlässig dem bisherigen E-Mail-Verlauf zugeordnet werden. Du kannst das Zitat entfernen und sie stattdessen als neue Nachricht senden.';

  @override
  String get chatCrossAccountReplyStartNew => 'Neue Nachricht beginnen';

  @override
  String get chatComposerEmptyMessage => 'Nachricht darf nicht leer sein.';

  @override
  String get chatComposerEmailUnavailable =>
      'E-Mail-Versand ist in diesem Chat nicht verfügbar.';

  @override
  String get chatComposerFileUploadUnavailable =>
      'Datei-Upload ist auf diesem Server nicht verfügbar.';

  @override
  String get chatComposerSelectRecipient =>
      'Wähle mindestens einen Empfänger aus.';

  @override
  String get chatComposerEmailRecipientUnavailable =>
      'E-Mail ist für einen oder mehrere Empfänger nicht verfügbar.';

  @override
  String get chatComposerEmailAttachmentRecipientRequired =>
      'Füge einen E-Mail-Empfänger hinzu, um Anhänge zu senden.';

  @override
  String get chatComposerDraftRecipientsUnavailable =>
      'Empfänger für diesen Entwurf konnten nicht ermittelt werden.';

  @override
  String get chatComposerSendFailed =>
      'Nachricht konnte nicht gesendet werden. Bitte erneut versuchen.';

  @override
  String composerSendFailedTo(String names) {
    return 'Senden an $names fehlgeschlagen.';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return 'Der Versand an $names konnte nicht bestätigt werden.';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return 'Für $names wurde kein Sendeversuch unternommen.';
  }

  @override
  String get chatComposerPartialSendWarning =>
      'Ein Teil des Inhalts wurde möglicherweise bereits gesendet. Wenn du diesen Entwurf erneut sendest, können Duplikate entstehen.';

  @override
  String get chatComposerAttachmentBundleFailed =>
      'Anhänge konnten nicht gebündelt werden. Bitte erneut versuchen.';

  @override
  String get chatEmailOfflineRetryMessage =>
      'E-Mail ist offline. Versuche es erneut, sobald die Synchronisierung wiederhergestellt ist.';

  @override
  String get chatEmailOfflineDraftsFallback =>
      'E-Mail ist offline. Nachrichten werden in Entwürfen gespeichert, bis die Verbindung zurückkehrt.';

  @override
  String get chatEmailSyncRefreshing =>
      'E-Mail-Synchronisierung wird aktualisiert...';

  @override
  String get chatEmailSyncFailed =>
      'E-Mail-Synchronisierung fehlgeschlagen. Bitte erneut versuchen.';

  @override
  String get chatReadOnly => 'Nur Lesen';

  @override
  String get chatUnarchivePrompt =>
      'Entarchiviere, um neue Nachrichten zu senden.';

  @override
  String get chatEmojiPicker => 'Emoji-Auswahl';

  @override
  String get emojiSkinTone => 'Hautton';

  @override
  String get emojiSkinToneAsShown => 'Wie angezeigt';

  @override
  String get emojiSkinToneLight => 'Hell';

  @override
  String get emojiSkinToneMediumLight => 'Mittelhell';

  @override
  String get emojiSkinToneMedium => 'Mittel';

  @override
  String get emojiSkinToneMediumDark => 'Mitteldunkel';

  @override
  String get emojiSkinToneDark => 'Dunkel';

  @override
  String get emojiNoRecents => 'Keine zuletzt verwendeten Emojis';

  @override
  String get emojiCategoryRecent => 'Zuletzt verwendet';

  @override
  String get emojiCategorySmileys => 'Smileys und Personen';

  @override
  String get emojiCategoryAnimals => 'Tiere und Natur';

  @override
  String get emojiCategoryFoods => 'Essen und Trinken';

  @override
  String get emojiCategoryActivities => 'Aktivitäten';

  @override
  String get emojiCategoryTravel => 'Reisen und Orte';

  @override
  String get emojiCategoryObjects => 'Objekte';

  @override
  String get emojiCategorySymbols => 'Symbole';

  @override
  String get emojiCategoryFlags => 'Flaggen';

  @override
  String get emojiBackspace => 'Rücktaste';

  @override
  String get calendarLocationHistorySuggestion => 'Aus deinen Aufgaben';

  @override
  String get calendarLocationSuggestedSuggestion => 'Vorgeschlagen';

  @override
  String get chatShowingDirectOnly => 'Nur direkte Nachrichten anzeigen';

  @override
  String get chatShowingAll => 'Alle Nachrichten anzeigen';

  @override
  String get chatMuteNotifications => 'Benachrichtigungen stummschalten';

  @override
  String get chatEnableNotifications => 'Benachrichtigungen aktivieren';

  @override
  String get chatMoveToInbox => 'In den Posteingang verschieben';

  @override
  String get chatReportSpam => 'Als Spam markieren';

  @override
  String get chatInvite => 'Einladen';

  @override
  String get chatReactionsNone => 'Noch keine Reaktionen';

  @override
  String get chatReactionsPrompt =>
      'Tippe auf eine Reaktion, um deine hinzuzufügen oder zu entfernen';

  @override
  String get chatReactionsPick => 'Wähle ein Emoji zum Reagieren';

  @override
  String get chatMucReferencePending =>
      'Warte auf die Raum-Bestätigung, bevor Antworten, Anheften und Reaktionen verfügbar sind.';

  @override
  String get chatMucReferenceUnavailable =>
      'Antworten, Anheften und Reaktionen sind verfügbar, sobald der Raum diese Nachricht bestätigt.';

  @override
  String get chatActionReply => 'Antworten';

  @override
  String get chatActionForward => 'Weiterleiten';

  @override
  String get chatActionResend => 'Erneut senden';

  @override
  String get chatActionSendAgain => 'Erneut senden...';

  @override
  String get chatActionEdit => 'Bearbeiten';

  @override
  String get chatActionRevoke => 'Widerrufen';

  @override
  String get chatActionCopy => 'Kopieren';

  @override
  String get chatActionCopySubject => 'Betreff kopieren';

  @override
  String get chatActionShare => 'Teilen';

  @override
  String get chatActionAddToCalendar => 'Zum Kalender hinzufügen';

  @override
  String get chatCalendarTaskCopyActionLabel => 'In den Kalender kopieren';

  @override
  String get chatCalendarTaskImportConfirmTitle => 'Zum Kalender hinzufügen?';

  @override
  String get chatCalendarTaskImportConfirmMessage =>
      'Diese Aufgabe stammt aus dem Chat. Füge sie deinem Kalender hinzu, um sie zu verwalten oder zu bearbeiten.';

  @override
  String get chatCalendarTaskImportConfirmLabel => 'Zum Kalender hinzufügen';

  @override
  String get chatCalendarTaskImportCancelLabel => 'Nicht jetzt';

  @override
  String get chatCalendarTaskCopyUnavailableMessage =>
      'Kalender ist nicht verfügbar.';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage =>
      'Aufgabe bereits hinzugefügt.';

  @override
  String get chatCalendarTaskCopySuccessMessage => 'Aufgabe kopiert.';

  @override
  String get chatActionDetails => 'Einzelheiten';

  @override
  String get chatActionSelect => 'Auswählen';

  @override
  String get chatActionReact => 'Reagieren';

  @override
  String get chatContactRenameAction => 'Umbenennen';

  @override
  String get chatContactEditAction => 'Kontakt bearbeiten';

  @override
  String get chatContactRenameTooltip => 'Kontakt umbenennen';

  @override
  String get chatVerifiedServerAnnouncementTooltip =>
      'Verifizierte Server-Ankündigung';

  @override
  String get chatContactRenameTitle => 'Kontakt umbenennen';

  @override
  String get chatContactRenameDescription =>
      'Wähle den Anzeigenamen für diesen Kontakt.';

  @override
  String get chatContactRenamePlaceholder => 'Anzeigename';

  @override
  String get chatContactRenameReset => 'Auf Standard zurücksetzen';

  @override
  String get chatContactRenameSave => 'Speichern';

  @override
  String get chatContactRenameSuccess => 'Anzeigename aktualisiert';

  @override
  String get chatContactRenameFailure =>
      'Kontakt konnte nicht umbenannt werden';

  @override
  String get chatComposerSemantics => 'Nachrichteneingabe';

  @override
  String get draftSaved => 'Entwurf gespeichert';

  @override
  String get draftAutosaved => 'Gespeichert';

  @override
  String get draftAutosaving => 'Wird automatisch gespeichert…';

  @override
  String get draftAutosave => 'Automatisch speichern';

  @override
  String get draftErrorTitle => 'Hoppla';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': 'Blau',
      'gray': 'Grau',
      'green': 'Grün',
      'neutral': 'Neutral',
      'orange': 'Orange',
      'red': 'Rot',
      'rose': 'Rosé',
      'slate': 'Schiefer',
      'stone': 'Stein',
      'violet': 'Violett',
      'yellow': 'Gelb',
      'zinc': 'Zink',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => 'Tarifname nicht verfügbar';

  @override
  String get draftEmptyTitle => 'Leerer Entwurf';

  @override
  String settingsOverridesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Chat-Ausnahmen',
      one: '1 Chat-Ausnahme',
    );
    return '$_temp0';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return 'Standard-Absendername: $name';
  }

  @override
  String get chatEncryptionSummary =>
      'Nachrichtentext und Dateien mit OMEMO verschlüsseln.';

  @override
  String get emailRecipientRulesIntro =>
      'Eingehende E-Mails nach Absender-, An- oder Cc-Adresse gruppieren.';

  @override
  String get draftNoRecipients => 'Keine Empfänger';

  @override
  String get draftSeparateEmails =>
      'Jeder Empfänger erhält eine eigene E-Mail.';

  @override
  String get draftSeparateEmailsMixed =>
      'E-Mail-Empfänger erhalten jeweils eine eigene E-Mail.';

  @override
  String get draftSubjectSemantics => 'E-Mail-Betreff';

  @override
  String get draftSubjectHintOptional => 'Betreff (optional)';

  @override
  String get draftMessageSemantics => 'Nachrichtentext';

  @override
  String get draftMessageHint => 'Nachricht';

  @override
  String get draftSendingStatus => 'Wird gesendet...';

  @override
  String get draftSendingEllipsis => 'Wird gesendet…';

  @override
  String get draftSend => 'Entwurf senden';

  @override
  String get emailSendConfirmTitle => 'E-Mail vor dem Senden prüfen';

  @override
  String get emailSendConfirmMessage =>
      'Bestätige die Empfänger und den Inhalt unten vor dem Senden.';

  @override
  String get emailSendConfirmRecipientsLabel => 'Empfänger';

  @override
  String get emailSendConfirmBodyLabel => 'Inhalt';

  @override
  String get emailSendConfirmEmptyBody => '(Kein Inhalt)';

  @override
  String get emailSendConfirmDontShowAgain => 'Nicht erneut anzeigen';

  @override
  String get draftDiscard => 'Verwerfen';

  @override
  String get draftGoBack => 'Zurück';

  @override
  String get conversationSendingAccount => 'Sendekonto';

  @override
  String get conversationChooseAccount => 'Sendekonto auswählen';

  @override
  String get conversationOpenWith => 'Öffnen mit';

  @override
  String get conversationAccountUnavailable => 'Konto nicht verfügbar';

  @override
  String conversationPrincipalOnly(String account) {
    return 'Diese Aktion ist nur über $account verfügbar. Verknüpfte Konten werden nicht unterstützt.';
  }

  @override
  String get chatSettingsSafety => 'Sicherheit';

  @override
  String get draftSave => 'Entwurf speichern';

  @override
  String get recipientOpenGroupChat =>
      'Öffne den Gruppenchat, um dort eine Nachricht zu senden.';

  @override
  String get draftGroupUnsupported =>
      'Das Speichern von Entwürfen ist für Gruppenchats nicht verfügbar.';

  @override
  String get draftDuplicate => 'Entwurf duplizieren';

  @override
  String get draftDuplicated => 'Entwurf dupliziert.';

  @override
  String get draftDuplicateFailed => 'Entwurf konnte nicht dupliziert werden.';

  @override
  String get draftUnsavedChangesTitle => 'Ungespeicherte Änderungen';

  @override
  String get draftAttachmentInaccessible =>
      'Die ausgewählte Datei ist nicht zugänglich.';

  @override
  String get draftAttachmentFailed => 'Datei konnte nicht angehängt werden.';

  @override
  String get draftDiscarded => 'Entwurf verworfen.';

  @override
  String get draftDiscardFailed =>
      'Entwurf konnte nicht verworfen werden. Versuche es erneut.';

  @override
  String get draftSendFailed => 'Entwurf konnte nicht gesendet werden.';

  @override
  String get draftSendInProgress =>
      'Dieser Entwurf wird noch gesendet. Warte, bis der aktuelle Sendevorgang abgeschlossen ist, bevor du ihn erneut öffnest oder änderst.';

  @override
  String get draftConflictTitle => 'Entwurfsversion auswählen';

  @override
  String get draftConflictDescription =>
      'Dieser Entwurf wurde auf mehreren Geräten geändert. Wähle eine vollständige Version. Die Versionen werden nicht zusammengeführt.';

  @override
  String get draftConflictDiscardedVersion => 'Verworfener Entwurf';

  @override
  String get draftConflictSentVersion => 'Gesendeter Entwurf';

  @override
  String get draftConflictKeepVersion => 'Diese Version behalten';

  @override
  String get draftConflictChanged =>
      'Der Konflikt hat sich geändert. Prüfe die neuesten Versionen.';

  @override
  String get draftConflictUnavailable =>
      'Der Entwurfskonflikt ist nicht verfügbar. Versuche es erneut.';

  @override
  String get draftConflictSendBlocked =>
      'Öffne diesen Entwurf erneut und prüfe ihn vor dem Senden.';

  @override
  String get draftSyncPayloadTooLarge => 'Zu groß zum Synchronisieren';

  @override
  String get draftSyncAttachmentUnavailable => 'Anhang nicht verfügbar';

  @override
  String get messageXmppContentTooLong =>
      'Diese Nachricht ist zu groß, um sie über XMPP zu senden. Kürze die Nachricht oder den zitierten Inhalt.';

  @override
  String get messageEmailSubjectTooLong =>
      'Der E-Mail-Betreff ist zu lang. Kürze ihn vor dem Senden.';

  @override
  String get messageReactionLimitReached =>
      'Du hast das Reaktionslimit für diese Nachricht erreicht. Entferne eine deiner Reaktionen, bevor du eine weitere hinzufügst.';

  @override
  String get draftSyncFailed => 'Synchronisierung fehlgeschlagen';

  @override
  String draftLastModified(String timestamp) {
    return 'Zuletzt geändert: $timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry =>
      'Schließe diesen Entwurf und versuche dann erneut, ihn zu synchronisieren.';

  @override
  String get draftSyncRetryFailed =>
      'Die Entwurfssynchronisierung konnte nicht erneut versucht werden.';

  @override
  String get draftSearchOlder => 'Ältere Entwürfe durchsuchen';

  @override
  String get draftLoadOlder => 'Ältere Entwürfe laden';

  @override
  String get draftHistoryPageChecked => 'Ältere Entwürfe geprüft';

  @override
  String get draftHistoryCheckAgain => 'Keine weiteren Entwürfe gefunden';

  @override
  String get draftHistoryLoadFailed =>
      'Ältere Entwürfe konnten nicht geladen werden';

  @override
  String get draftRefreshIncomplete =>
      'Einige Entwurfsaktualisierungen wurden noch nicht geladen.';

  @override
  String get draftHistoryReconnect =>
      'Stell die Verbindung wieder her, um ältere Entwürfe zu laden.';

  @override
  String get draftHistoryUnavailable =>
      'Für dieses Konto ist kein Entwurfsverlauf verfügbar.';

  @override
  String get emailSubmissionUnknown =>
      'Axichat konnte nicht bestätigen, ob diese E-Mail gesendet wurde. Erneutes Senden könnte ein Duplikat erzeugen.';

  @override
  String get emailSubmissionLocalRecordFailed =>
      'Die E-Mail wurde zum Versand angenommen, aber Axichat konnte ihren Status auf diesem Gerät nicht speichern.';

  @override
  String get draftOpen => 'Entwurf öffnen';

  @override
  String get draftPartialSendNotice =>
      'Ein Teil des Inhalts wurde möglicherweise bereits gesendet. Wenn du diesen Entwurf erneut sendest, können Duplikate entstehen.';

  @override
  String get draftSent => 'Gesendet';

  @override
  String get draftSentClearFailed =>
      'Gesendet, aber der gespeicherte Entwurf konnte nicht entfernt werden. Verwirf ihn, bevor du weiterschreibst.';

  @override
  String get draftValidationNoContent =>
      'Betreff, Nachricht oder Anhang hinzufügen';

  @override
  String draftFileMissing(Object path) {
    return 'Datei existiert unter $path nicht mehr.';
  }

  @override
  String get draftAttachmentPreview => 'Vorschau';

  @override
  String get draftRemoveAttachment => 'Anhang entfernen';

  @override
  String get draftNoAttachments => 'Noch keine Anhänge';

  @override
  String get draftAttachmentsLabel => 'Anhänge';

  @override
  String get draftAddAttachment => 'Anhang hinzufügen';

  @override
  String draftTaskDue(Object date) {
    return 'Fällig $date';
  }

  @override
  String get draftTaskNoSchedule => 'Kein Termin';

  @override
  String get draftTaskUntitled => 'Unbenannte Aufgabe';

  @override
  String get chatBack => 'Zurück';

  @override
  String get chatErrorLabel => 'Fehler!';

  @override
  String get chatSelfTitle => 'Ich';

  @override
  String get chatSenderYou => 'Du';

  @override
  String get chatInviteAlreadyInRoom => 'Bereits in diesem Raum.';

  @override
  String get chatInviteWrongAccount =>
      'Die Einladung gilt nicht für dieses Konto.';

  @override
  String get chatShareNoText => 'Nachricht enthält keinen Text zum Teilen.';

  @override
  String get chatShareFallbackSubject => 'Axichat-Nachricht';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return 'Geteilt aus $chatTitle';
  }

  @override
  String get chatCalendarNoText =>
      'Nachricht enthält keinen Text für den Kalender.';

  @override
  String get chatCalendarUnavailable => 'Kalender ist gerade nicht verfügbar.';

  @override
  String get chatCopyNoText =>
      'Ausgewählte Nachrichten enthalten keinen Text zum Kopieren.';

  @override
  String get chatCopySuccessMessage => 'In die Zwischenablage kopiert';

  @override
  String get chatShareSelectedNoText =>
      'Ausgewählte Nachrichten enthalten keinen Text zum Teilen.';

  @override
  String get chatForwardInviteForbidden =>
      'Einladungen können nicht weitergeleitet werden.';

  @override
  String get chatForwardedMessageHeader => 'Weitergeleitete Nachricht';

  @override
  String get chatForwardedFromLabel => 'Von';

  @override
  String get chatForwardedDateLabel => 'Datum';

  @override
  String get chatForwardedSubjectLabel => 'Betreff';

  @override
  String get chatAddToCalendarNoText =>
      'Ausgewählte Nachrichten enthalten keinen Text für den Kalender.';

  @override
  String get chatComposerAttachmentWarning =>
      'Große Anhänge werden separat an jeden Empfänger gesendet und können länger dauern.';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Empfänger',
      one: 'Empfänger',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return 'Betreff \"$subject\" konnte nicht an $count $recipientLabel gesendet werden.';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return 'Senden an $count $recipientLabel fehlgeschlagen.';
  }

  @override
  String get chatFanOutRetry => 'Erneut versuchen';

  @override
  String get chatSubjectSemantics => 'E-Mail-Betreff';

  @override
  String get chatSubjectHint => 'Betreff';

  @override
  String get chatCollapseLongEmails => 'Lange E-Mails einklappen';

  @override
  String get chatExpandLongEmails => 'Lange E-Mails ausklappen';

  @override
  String get chatAttachmentTooltip => 'Anhänge';

  @override
  String get chatImportantMessagesTooltip => 'Wichtige Nachrichten';

  @override
  String get chatPinnedMessagesTooltip => 'Angeheftete Nachrichten';

  @override
  String get chatPinnedMessagesTitle => 'Angeheftete Nachrichten';

  @override
  String get chatAddMessageToFolder => 'Zu Ordner hinzufügen...';

  @override
  String get chatPinMessage => 'Nachricht anheften';

  @override
  String get chatUnpinMessage => 'Anheften aufheben';

  @override
  String get chatPinMessageUnavailable =>
      'Diese Nachricht kann noch nicht angeheftet werden.';

  @override
  String get chatMessageAlreadyPinned => 'Bereits angeheftet.';

  @override
  String get chatMessagePinned => 'Nachricht angeheftet.';

  @override
  String get chatMessageUnpinned => 'Nachricht nicht mehr angeheftet.';

  @override
  String get chatPinnedEmptyState => 'Noch keine angehefteten Nachrichten.';

  @override
  String get chatPinnedLoadFailure =>
      'Angeheftete Nachrichten konnten nicht geladen werden.';

  @override
  String get chatPinnedMissingMessage =>
      'Angeheftete Nachricht ist nicht verfügbar.';

  @override
  String get chatPinnedNoticeBanner => 'Neue angeheftete Nachricht';

  @override
  String get importantMessagesEmpty => 'Noch keine wichtigen Nachrichten';

  @override
  String get chatSendMessageTooltip => 'Nachricht senden';

  @override
  String get chatBlockAction => 'Blockieren';

  @override
  String get chatReactionMore => 'Mehr';

  @override
  String get chatQuotedNoContent => '(kein Inhalt)';

  @override
  String get chatReplyingTo => 'AW:';

  @override
  String get chatReplyingToComposer => 'Antwort auf...';

  @override
  String get chatForwardPrefix => 'WG:';

  @override
  String get chatCancelReply => 'Antwort abbrechen';

  @override
  String get chatMessageRetracted => '(zurückgezogen)';

  @override
  String get chatMessageEdited => '(bearbeitet)';

  @override
  String get chatGuestAttachmentsDisabled =>
      'Anhänge sind in der Vorschau deaktiviert.';

  @override
  String get chatGuestSubtitle => 'Gastvorschau • Lokal gespeichert';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count mehr',
      one: '+1 mehr',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => 'Einklappen';

  @override
  String recipientsSemantics(int count, Object state) {
    return 'Empfänger $count, $state';
  }

  @override
  String get recipientsStateCollapsed => 'eingeklappt';

  @override
  String get recipientsStateExpanded => 'ausgeklappt';

  @override
  String get recipientsHintExpand => 'Zum Aufklappen drücken';

  @override
  String get recipientsHintCollapse => 'Zum Einklappen drücken';

  @override
  String get recipientsHeaderTitle => 'Senden an...';

  @override
  String get recipientsFallbackLabel => 'Empfänger';

  @override
  String get recipientsAddHint => 'Hinzufügen...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return '$recipient entfernen';
  }

  @override
  String get chatGuestScriptWelcome =>
      'Willkommen bei Axichat: Chat, E-Mail und Kalender an einem Ort.';

  @override
  String get chatGuestScriptExternalQuestion =>
      'Sieht gut aus. Kann ich Personen erreichen, die nicht auf Axichat sind?';

  @override
  String get chatGuestScriptExternalAnswer =>
      'Ja: sende chat-formattierte E-Mails an Gmail, Outlook, Tuta und mehr. Wenn beide Axichat nutzen, gibt es zusätzlich Gruppenchats, Reaktionen, Zustellbestätigungen und mehr.';

  @override
  String get chatGuestScriptOfflineQuestion =>
      'Funktioniert es offline oder im Gastmodus?';

  @override
  String get chatGuestScriptOfflineAnswer =>
      'Ja: Offline-Funktionalität ist eingebaut und der Kalender funktioniert auch im Gastmodus ohne Konto oder Internet.';

  @override
  String get chatGuestScriptKeepUpQuestion =>
      'Wie hilft es mir, alles im Blick zu behalten?';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      'Unser Kalender bietet explizite Terminplanung, Eisenhower-Matrix, Drag-and-drop und Erinnerungen, damit du dich auf das Wesentliche konzentrieren kannst.';

  @override
  String get chatGuestScriptBubbleTip =>
      'Tippe auf eine Nachrichtenblase, um Optionen wie Weiterleiten, Antworten und Reagieren zu öffnen.';

  @override
  String get calendarAddTaskTitle => 'Aufgabe hinzufügen';

  @override
  String get calendarTaskNameRequired => 'Aufgabenname *';

  @override
  String get calendarTaskNameHint => 'Aufgabenname';

  @override
  String get calendarDescriptionHint => 'Beschreibung (optional)';

  @override
  String get calendarLocationHint => 'Ort (optional)';

  @override
  String get calendarScheduleLabel => 'Planen';

  @override
  String get calendarDeadlineLabel => 'Fällig';

  @override
  String get calendarInlineReminderDeadlineRequired =>
      'Wähle ein Fälligkeitsdatum und eine Uhrzeit.';

  @override
  String get calendarRepeatLabel => 'Wiederholen';

  @override
  String get calendarCancel => 'Abbrechen';

  @override
  String get calendarAddTaskAction => 'Aufgabe hinzufügen';

  @override
  String get calendarSelectionMode => 'Auswahlmodus';

  @override
  String get calendarExit => 'Beenden';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Aufgaben ausgewählt',
      one: '# Aufgabe ausgewählt',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => 'Aktionen';

  @override
  String get calendarSetPriority => 'Priorität festlegen';

  @override
  String get calendarClearSelection => 'Auswahl löschen';

  @override
  String get calendarExportSelected => 'Auswahl exportieren';

  @override
  String get calendarDeleteSelected => 'Auswahl löschen';

  @override
  String get calendarBatchEdit => 'Sammelbearbeitung';

  @override
  String get calendarBatchTitle => 'Titel';

  @override
  String get calendarBatchTitleHint =>
      'Titel für ausgewählte Aufgaben festlegen';

  @override
  String get calendarBatchDescription => 'Beschreibung';

  @override
  String get calendarBatchDescriptionHint =>
      'Beschreibung festlegen (leer lassen zum Löschen)';

  @override
  String get calendarBatchLocation => 'Ort';

  @override
  String get calendarBatchLocationHint =>
      'Ort festlegen (leer lassen zum Löschen)';

  @override
  String get calendarApplyChanges => 'Änderungen anwenden';

  @override
  String get calendarAdjustTime => 'Zeit anpassen';

  @override
  String get calendarSelectionRequired =>
      'Wähle Aufgaben aus, bevor du Änderungen anwendest.';

  @override
  String get calendarSelectionNone => 'Wähle zuerst Aufgaben zum Exportieren.';

  @override
  String get calendarSelectionChangesApplied =>
      'Änderungen auf ausgewählte Aufgaben angewendet.';

  @override
  String get calendarSelectionNoPending => 'Keine ausstehenden Änderungen.';

  @override
  String get calendarSelectionTitleBlank => 'Titel darf nicht leer sein.';

  @override
  String get calendarSelectionUnsavedChangesTitle =>
      'Ausstehende Auswahländerungen';

  @override
  String get calendarSelectionUnsavedChangesMessage =>
      'Änderungen anwenden, bevor du den Auswahlmodus verlässt?';

  @override
  String get calendarSelectionDiscardChanges => 'Verwerfen';

  @override
  String get calendarExportReady => 'Export gespeichert.';

  @override
  String calendarExportFailed(Object error) {
    return 'Ausgewählte Aufgaben konnten nicht exportiert werden: $error';
  }

  @override
  String get commonBack => 'Zurück';

  @override
  String get commonGoBack => 'Zurück';

  @override
  String get authVerifyPasswordAction => 'Passwort bestätigen';

  @override
  String get emailEncryptionEnableAction => 'Verschlüsselung aktivieren';

  @override
  String get emailEncryptionChooseKeyAction => 'Schlüsseleinrichtung wählen';

  @override
  String get composeTitle => 'Verfassen';

  @override
  String get draftComposeMessage => 'Nachricht verfassen';

  @override
  String get draftCompose => 'Verfassen';

  @override
  String get draftNewMessage => 'Neue Nachricht';

  @override
  String get draftRestore => 'Wiederherstellen';

  @override
  String get draftRestoreAction => 'Aus Entwurf wiederherstellen';

  @override
  String get draftForwardConvertAction => 'Als Klartext bearbeiten';

  @override
  String get draftForwardRemoveText => 'Weitergeleiteten Text entfernen';

  @override
  String get draftMinimize => 'Minimieren';

  @override
  String get draftUndo => 'Rückgängig';

  @override
  String get draftRedo => 'Wiederholen';

  @override
  String get draftExpand => 'Erweitern';

  @override
  String get draftExitFullscreen => 'Vollbild verlassen';

  @override
  String get draftCloseComposer => 'Composer schließen';

  @override
  String get draftsEmpty => 'Noch keine Entwürfe';

  @override
  String get draftsEmptyWithAttachments => 'Keine Entwürfe mit Anhängen';

  @override
  String get draftsDeleteConfirm => 'Entwurf löschen?';

  @override
  String get draftNoSubject => '(kein Betreff)';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Empfänger',
      one: '1 Empfänger',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => 'Konto wird erstellt…';

  @override
  String get authSecuringLogin => 'Anmeldung wird gesichert…';

  @override
  String get authLoggingIn => 'Anmeldung läuft…';

  @override
  String get authCancelLogin => 'Anmeldung abbrechen';

  @override
  String get authToggleSignup => 'Neu? Registrieren';

  @override
  String get authToggleLogin => 'Schon registriert? Anmelden';

  @override
  String get authGuestCalendarCta => 'Kalender testen (Gastmodus)';

  @override
  String get authLogin => 'Anmelden';

  @override
  String get authRememberMeLabel => 'Auf diesem Gerät angemeldet bleiben';

  @override
  String get authSignUp => 'Registrieren';

  @override
  String get authToggleSelected => 'Aktuelle Auswahl';

  @override
  String authToggleSelectHint(Object label) {
    return 'Aktivieren, um $label auszuwählen';
  }

  @override
  String get authUsername => 'Benutzername';

  @override
  String get authUsernameRequired => 'Benutzernamen eingeben';

  @override
  String get authUsernameRules =>
      'Verwende 4–20 Zeichen. Beginne mit einem Kleinbuchstaben (a–z). Danach sind Kleinbuchstaben, Zahlen (0–9), Punkte, Unterstriche und Bindestriche erlaubt.';

  @override
  String get authUsernameCaseInsensitive => 'Verwende Kleinbuchstaben.';

  @override
  String get authPassword => 'Passwort';

  @override
  String get authPasswordConfirm => 'Passwort bestätigen';

  @override
  String get authPasswordRequired => 'Passwort eingeben';

  @override
  String authPasswordMaxLength(Object max) {
    return 'Maximal $max Zeichen';
  }

  @override
  String get authPasswordsMismatch => 'Passwörter stimmen nicht überein';

  @override
  String get authPasswordPending => 'Passwort wird geprüft';

  @override
  String get authPasswordStrength => 'Passwortstärke';

  @override
  String get authPasswordBreached =>
      'Dieses Passwort ist in einem Datenleck aufgetaucht.';

  @override
  String get authPasswordSafetyUnavailable =>
      'Passwortsicherheit konnte nicht geprüft werden.';

  @override
  String get authPasswordStrengthNone => 'Keine';

  @override
  String get authPasswordStrengthWeak => 'Schwach';

  @override
  String get authPasswordStrengthMedium => 'Mittel';

  @override
  String get authPasswordStrengthStronger => 'Stärker';

  @override
  String get authPasswordRiskAcknowledgement => 'Ich verstehe das Risiko';

  @override
  String get authPasswordRiskError =>
      'Zum Fortfahren das Kästchen oben ankreuzen.';

  @override
  String get authPasswordRiskAllowBreach =>
      'Dieses Passwort trotz eines Leaks erlauben.';

  @override
  String get authPasswordRiskAllowWeak =>
      'Dieses Passwort zulassen, obwohl es als schwach gilt.';

  @override
  String get authPasswordRiskAllowUnavailable =>
      'Dieses Passwort erlauben, obwohl sein Leak-Status nicht geprüft werden konnte.';

  @override
  String get authSignupPending => 'Registrierung läuft';

  @override
  String get authLoginPending => 'Anmeldung läuft';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      'Willkommen zur nächsten Evolution von Messaging und E-Mail.\n\nAxichat ist noch unter dem Radar, daher sind die Speicherlimits derzeit niedrig und Nachrichten werden nur 31 Tage lang auf dem Server aufbewahrt. Die Limits werden im Laufe der Zeit erweitert. Bitte melde Bugs unter https://github.com/axichat/axichat/issues.\n\nViele Funktionen sind verfügbar, wenn du auf Nachrichtenblasen tippst. Tippe auf diese hier.\n\nFür eine zuverlässige Nachrichtenzustellung empfehlen wir, Hintergrundbenachrichtigungen in den Einstellungen zu aktivieren.';

  @override
  String get signupTitle => 'Registrieren';

  @override
  String get signupAccountChoiceTitle => 'Konto erstellen';

  @override
  String get signupAccountChoiceDescription =>
      'Erstelle dein axi.im-Konto auf axi.chat und melde dich anschließend hier an.';

  @override
  String get signupCreateOnWebsite => 'Konto auf axi.chat erstellen';

  @override
  String get signupUseAnotherServer => 'Anderen Server verwenden';

  @override
  String get signupStepUsername => 'Benutzername wählen';

  @override
  String get signupStepPassword => 'Passwort erstellen';

  @override
  String get signupStepCaptcha => 'Captcha prüfen';

  @override
  String get signupStepSetup => 'Einrichtung';

  @override
  String signupErrorPrefix(Object message) {
    return 'Fehler: $message';
  }

  @override
  String get signupChooseServer => 'Server wählen';

  @override
  String get signupCustomEndpointRequired =>
      'Wähle einen Server, um fortzufahren.';

  @override
  String get signupRegisterPrefix => 'Erstelle dein axi.im-Konto auf ';

  @override
  String get signupRegisterFormSuffix =>
      ' und melde dich dann hier an. Oder wähle einen eigenen Server.';

  @override
  String get signupCustomServerDomainRequired =>
      'Gib die Domain eines eigenen Servers ein.';

  @override
  String get authCustomServerTrailingDot =>
      'Entferne den Punkt am Ende der Serverdomain.';

  @override
  String get signupCaptchaUnavailable => 'Captcha nicht verfügbar';

  @override
  String get signupCaptchaChallenge => 'Captcha-Abfrage';

  @override
  String get signupCaptchaFailed =>
      'Captcha konnte nicht geladen werden. Versuche es erneut über „Neu laden“.';

  @override
  String get signupCaptchaLoading => 'Captcha wird geladen';

  @override
  String get signupCaptchaInstructions =>
      'Gib die Zeichen aus diesem Captcha ein.';

  @override
  String get signupCaptchaReload => 'Captcha neu laden';

  @override
  String get signupCaptchaReloadHint =>
      'Neues Captcha holen, falls unleserlich.';

  @override
  String get signupCaptchaPlaceholder => 'Obigen Text eingeben';

  @override
  String get signupCaptchaValidation => 'Text aus dem Bild eingeben';

  @override
  String get signupContinue => 'Weiter';

  @override
  String get signupProgressLabel => 'Registrierungsfortschritt';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return 'Schritt $current von $total: $currentLabel. $percent% abgeschlossen.';
  }

  @override
  String get signupProgressSection => 'Kontoeinrichtung';

  @override
  String get signupPasswordStrength => 'Passwortstärke';

  @override
  String get signupPasswordBreached =>
      'Dieses Passwort wurde in einer geleakten Datenbank gefunden.';

  @override
  String get signupStrengthNone => 'Keine';

  @override
  String get signupStrengthWeak => 'Schwach';

  @override
  String get signupStrengthMedium => 'Mittel';

  @override
  String get signupStrengthStronger => 'Stärker';

  @override
  String get signupRiskAcknowledgement => 'Ich verstehe das Risiko';

  @override
  String get signupRiskError => 'Zum Fortfahren das Kästchen oben ankreuzen.';

  @override
  String get signupRiskAllowBreach =>
      'Dieses Passwort trotz eines Leaks erlauben.';

  @override
  String get signupRiskAllowWeak =>
      'Dieses Passwort zulassen, obwohl es als schwach gilt.';

  @override
  String get signupCaptchaErrorMessage =>
      'Captcha kann nicht geladen werden.\nZum Wiederholen auf Aktualisieren tippen.';

  @override
  String get signupAvatarRenderError =>
      'Dieses Avatar konnte nicht gerendert werden.';

  @override
  String get signupAvatarLoadError =>
      'Dieses Avatar konnte nicht geladen werden.';

  @override
  String get signupAvatarReadError =>
      'Dieses Bild konnte nicht gelesen werden.';

  @override
  String get signupAvatarOpenError =>
      'Diese Datei konnte nicht geöffnet werden.';

  @override
  String get signupAvatarInvalidImage => 'Diese Datei ist kein gültiges Bild.';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return 'Avatar muss unter $kilobytes KB bleiben.';
  }

  @override
  String get signupAvatarProcessError =>
      'Dieses Bild kann nicht verarbeitet werden.';

  @override
  String get signupAvatarEdit => 'Avatar bearbeiten';

  @override
  String get signupAvatarUploadImage => 'Bild hochladen';

  @override
  String get signupAvatarUpload => 'Hochladen';

  @override
  String get signupAvatarShuffle => 'Standard zufällig wählen';

  @override
  String get signupAvatarMenuDescription =>
      'Wir veröffentlichen den Avatar, sobald dein XMPP-Konto erstellt ist.';

  @override
  String get avatarSaveAvatar => 'Avatar speichern';

  @override
  String get avatarUseThis => 'Avatar festlegen';

  @override
  String get signupAvatarBackgroundColor => 'Hintergrundfarbe';

  @override
  String get signupAvatarDefaultsTitle => 'Standard-Avatare';

  @override
  String get signupAvatarCategoryAbstract => 'Abstrakt';

  @override
  String get signupAvatarCategoryScience => 'Wissenschaft';

  @override
  String get signupAvatarCategorySports => 'Sport';

  @override
  String get signupAvatarCategoryMusic => 'Musik';

  @override
  String get notificationsRestartTitle =>
      'App neu starten, um Benachrichtigungen zu aktivieren';

  @override
  String get notificationsRestartSubtitle =>
      'Die Berechtigungen sind erteilt. Schließe Axichat und öffne die App erneut, um Nachrichten im Hintergrund zu empfangen.';

  @override
  String get notificationsMessageToggle => 'Hintergrundbenachrichtigungen';

  @override
  String get notificationsPermissionEnabled =>
      'Benachrichtigungen sind auf diesem Gerät erlaubt.';

  @override
  String get notificationsPermissionDisabled =>
      'Benachrichtigungen sind auf diesem Gerät nicht erlaubt.';

  @override
  String get notificationsPermissionEnable => 'Benachrichtigungen aktivieren';

  @override
  String get notificationsPermissionSettings =>
      'Benachrichtigungseinstellungen öffnen';

  @override
  String get notificationsPermissionFailed =>
      'Die Benachrichtigungsberechtigung konnte nicht aktualisiert werden. Versuche es erneut.';

  @override
  String get notificationsRequiresRestart =>
      'Auch dann Nachrichten empfangen, wenn Axichat im Hintergrund läuft.';

  @override
  String get notificationsDialogTitle =>
      'Nachrichtenbenachrichtigungen aktivieren';

  @override
  String get notificationsDialogIgnore => 'Nicht jetzt';

  @override
  String get notificationsDialogContinue => 'Benachrichtigungen aktivieren';

  @override
  String get notificationsDialogDescription =>
      'Empfange weiterhin Nachrichten, während Axichat im Hintergrund läuft. Einzelne Chats kannst du später stummschalten.';

  @override
  String get calendarAdjustStartMinus => 'Start -15 Min';

  @override
  String get calendarAdjustStartPlus => 'Start +15 Min';

  @override
  String get calendarAdjustEndMinus => 'Ende -15 Min';

  @override
  String get calendarAdjustEndPlus => 'Ende +15 Min';

  @override
  String get calendarCopyToClipboardAction => 'In Zwischenablage kopieren';

  @override
  String calendarCopyLocation(Object location) {
    return 'Ort: $location';
  }

  @override
  String get calendarTaskCopied => 'Aufgabe kopiert';

  @override
  String get calendarTaskCopiedPasteInstructionPointer =>
      'Aufgabe kopiert. Klicke mit der rechten Maustaste auf eine Kalenderzelle, um sie einzufügen.';

  @override
  String get calendarTaskCopiedPasteInstructionTouch =>
      'Aufgabe kopiert. Drücke lange auf eine Kalenderzelle, um sie einzufügen.';

  @override
  String get calendarTaskCopiedClipboard =>
      'Aufgabe in die Zwischenablage kopiert';

  @override
  String get calendarCopyTask => 'Aufgabe kopieren';

  @override
  String get calendarDeleteTask => 'Aufgabe löschen';

  @override
  String get calendarSelectionNoneShort => 'Keine Aufgaben ausgewählt.';

  @override
  String get calendarSelectionMixedRecurrence =>
      'Aufgaben haben unterschiedliche Wiederholungen. Änderungen gelten für alle ausgewählten Aufgaben.';

  @override
  String get calendarSelectionNoTasksHint =>
      'Keine Aufgaben ausgewählt. Nutze „Auswählen“ im Kalender, um Aufgaben zum Bearbeiten zu wählen.';

  @override
  String get calendarSelectionRemove => 'Aus Auswahl entfernen';

  @override
  String get calendarAdvancedLabel => 'Erweitert';

  @override
  String get calendarTaskDetailsSection => 'Details';

  @override
  String get calendarTaskSortTooltip => 'Aufgaben sortieren';

  @override
  String get calendarTaskSortManual => 'Manuell';

  @override
  String get calendarTaskOrderSaveFailed =>
      'Die Reihenfolge der Aufgaben konnte nicht gespeichert werden.';

  @override
  String get calendarReminderOrderSaveFailed =>
      'Die Reihenfolge der Erinnerungen konnte nicht gespeichert werden.';

  @override
  String get calendarTaskSortDateAdded => 'Hinzugefügt';

  @override
  String get calendarTaskSortImportance => 'Wichtigkeit';

  @override
  String get calendarUnscheduledTitle => 'Nicht terminierte Aufgaben';

  @override
  String get calendarUnscheduledEmptyLabel =>
      'Keine nicht terminierten Aufgaben';

  @override
  String get calendarUnscheduledEmptyHint =>
      'Hinzugefügte Aufgaben erscheinen hier';

  @override
  String get calendarRemindersTitle => 'Erinnerungen';

  @override
  String get calendarRemindersEmptyLabel => 'Noch keine Erinnerungen';

  @override
  String get calendarRemindersEmptyHint =>
      'Füge eine Frist hinzu, um eine Erinnerung zu erstellen';

  @override
  String get calendarNothingHere => 'Hier gibt es noch nichts';

  @override
  String get calendarTaskNotFound => 'Aufgabe nicht gefunden';

  @override
  String get calendarDayEventsTitle => 'Tagestermine';

  @override
  String get calendarDayEventsEmpty => 'Keine Tagesereignisse fur dieses Datum';

  @override
  String get calendarMonthEmpty =>
      'Keine Ereignisse oder Besprechungen in diesem Monat';

  @override
  String get calendarMonthAgendaTitle =>
      'Besprechungen und ganztägige Ereignisse';

  @override
  String get calendarMonthAgendaDescription =>
      'Geplante Aufgaben findest du in der Tagesansicht.';

  @override
  String get calendarDayEventsAdd => 'Tagestermin hinzufügen';

  @override
  String get accessibilityNewContactLabel => 'Kontaktadresse';

  @override
  String get accessibilityNewContactHint => 'jemand@beispiel.de';

  @override
  String get accessibilityStartChat => 'Chat starten';

  @override
  String get accessibilityStartChatHint =>
      'Diese Adresse senden, um eine Unterhaltung zu beginnen.';

  @override
  String get accessibilityMessagesEmpty => 'Noch keine Nachrichten';

  @override
  String get accessibilityMessageNoContent => 'Kein Nachrichteninhalt';

  @override
  String get accessibilityActionsTitle => 'Aktionen';

  @override
  String get accessibilityReadNewMessages => 'Neue Nachrichten lesen';

  @override
  String get accessibilityUnreadSummaryDescription =>
      'Konzentriere dich auf Unterhaltungen mit ungelesenen Nachrichten';

  @override
  String get accessibilityStartNewChat => 'Neuen Chat starten';

  @override
  String get accessibilityStartNewChatDescription =>
      'Kontakt auswählen oder Adresse eingeben';

  @override
  String get accessibilityInvitesTitle => 'Einladungen';

  @override
  String get accessibilityPendingInvites => 'Ausstehende Einladungen';

  @override
  String get accessibilityAcceptInvite => 'Einladung annehmen';

  @override
  String get accessibilityInviteAccepted => 'Einladung angenommen';

  @override
  String get accessibilityInviteDismissed => 'Einladung abgelehnt';

  @override
  String get accessibilityInviteUpdateFailed =>
      'Einladung konnte nicht aktualisiert werden';

  @override
  String get accessibilityUnreadEmpty => 'Keine ungelesenen Unterhaltungen';

  @override
  String get accessibilityInvitesEmpty => 'Keine ausstehenden Einladungen';

  @override
  String get accessibilityMessagesTitle => 'Nachrichten';

  @override
  String get accessibilityNoConversationSelected =>
      'Keine Unterhaltung ausgewählt';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return 'Nachrichten mit $name';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender um $timestamp: $body';
  }

  @override
  String get accessibilityMessageSent => 'Nachricht gesendet.';

  @override
  String get accessibilityDiscardWarning =>
      'Verlasse den Schritt erneut, um deine ungespeicherten Änderungen zu verwerfen.';

  @override
  String get accessibilityDraftLoaded =>
      'Entwurf geladen. Drücke Escape zum Beenden oder Speichern, um Änderungen zu behalten.';

  @override
  String accessibilityDraftLabel(Object id) {
    return 'Entwurf $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return 'Entwurf an $recipients';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return 'Neue Nachricht von $sender um $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return 'Anhang: $filename';
  }

  @override
  String get accessibilityAttachmentGeneric => 'Anhang';

  @override
  String get accessibilityUploadAvailable => 'Upload verfügbar';

  @override
  String get accessibilityUnknownContact => 'Unbekannter Kontakt';

  @override
  String get accessibilityChooseContact => 'Kontakt auswählen';

  @override
  String get accessibilityUnreadConversations => 'Ungelesene Unterhaltungen';

  @override
  String get accessibilityStartNewAddress => 'Neue Adresse eingeben';

  @override
  String accessibilityConversationWith(Object name) {
    return 'Unterhaltung mit $name';
  }

  @override
  String get accessibilityConversationLabel => 'Unterhaltung';

  @override
  String get accessibilityDialogLabel => 'Dialog für Bedienungshilfen';

  @override
  String get accessibilityDialogHint =>
      'Drücke Tab für Tastenkürzel, nutze Pfeiltasten in Listen, Shift plus Pfeile für Gruppenwechsel oder Escape zum Beenden.';

  @override
  String get accessibilityNoActionsAvailable =>
      'Derzeit keine Aktionen verfügbar';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return 'Schritt $position von $total: $label. Aktivieren, um zu diesem Schritt zu springen.';
  }

  @override
  String get accessibilityShortcutOpenMenu => 'Menü öffnen';

  @override
  String get accessibilityShortcutBack => 'Einen Schritt zurück oder schließen';

  @override
  String get accessibilityShortcutNextFocus => 'Nächstes Fokusziel';

  @override
  String get accessibilityShortcutPreviousFocus => 'Vorheriges Fokusziel';

  @override
  String get accessibilityShortcutActivateItem => 'Element aktivieren';

  @override
  String get accessibilityShortcutNextItem => 'Nächstes Element';

  @override
  String get accessibilityShortcutPreviousItem => 'Vorheriges Element';

  @override
  String get accessibilityShortcutNextGroup => 'Nächste Gruppe';

  @override
  String get accessibilityShortcutPreviousGroup => 'Vorherige Gruppe';

  @override
  String get accessibilityShortcutFirstItem => 'Erstes Element';

  @override
  String get accessibilityShortcutLastItem => 'Letztes Element';

  @override
  String get shortcutEnableTitle => 'Tastenkürzel aktivieren?';

  @override
  String get shortcutEnableDescription =>
      'Aktiviere Tastenkürzel auf diesem Gerät und führe den Befehl jetzt aus. Du kannst die Kürzel in den Einstellungen ändern.';

  @override
  String get shortcutEnable => 'Aktivieren';

  @override
  String get shortcutKeepOff => 'Deaktiviert lassen';

  @override
  String get shortcutRestore => 'Standard wiederherstellen';

  @override
  String get shortcutUnassigned => 'Nicht zugewiesen';

  @override
  String get shortcutRecord => 'Tastenkombination drücken. Esc zum Abbrechen.';

  @override
  String get shortcutReserved =>
      'Wähle eine andere Kombination mit Strg oder ⌘ und einem Buchstaben oder einer Zahl.';

  @override
  String get shortcutDuplicate => 'Dieses Tastenkürzel wird bereits verwendet.';

  @override
  String get shortcutNavigation => 'Tastaturnavigation';

  @override
  String get shortcutZoomReset => 'Zoom zurücksetzen';

  @override
  String get accessibilityKeyboardShortcutsTitle => 'Tastaturkürzel';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return 'Tastaturkürzel: $description';
  }

  @override
  String get accessibilityTextFieldHint =>
      'Text eingeben. Tab zum Weitergehen oder Escape zum Zurückgehen bzw. Schließen.';

  @override
  String get accessibilityLoadingLabel => 'Wird geladen';

  @override
  String get accessibilityComposerPlaceholder => 'Nachricht eingeben';

  @override
  String accessibilityRecipientLabel(Object name) {
    return 'Empfänger $name';
  }

  @override
  String get accessibilityRecipientRemoveHint =>
      'Mit Rückschritt oder Entf-Taste entfernen';

  @override
  String get accessibilityMessageActionsLabel => 'Nachrichtenaktionen';

  @override
  String get accessibilityMessageActionsHint =>
      'Als Entwurf speichern oder diese Nachricht senden';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return 'Nachricht $position von $total';
  }

  @override
  String get accessibilityNoMessages => 'Keine Nachrichten';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return 'Von $sender um $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return 'Von $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      'Mit den Pfeiltasten zwischen Nachrichten wechseln. Shift plus Pfeile wechselt die Gruppe. Escape beendet.';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return '$section-Bereich mit $count Einträgen';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return 'Aktionsliste mit $count Einträgen';
  }

  @override
  String get accessibilityActionListHint =>
      'Mit Pfeiltasten bewegen, Shift plus Pfeile für Gruppen, Home/Ende zum Springen, Enter zum Ausführen, Escape zum Beenden.';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return 'Element $position von $total in $section';
  }

  @override
  String get accessibilityActionReadOnlyHint =>
      'Mit den Pfeiltasten durch die Liste bewegen';

  @override
  String get accessibilityActionActivateHint => 'Drücke Enter zum Aktivieren';

  @override
  String get accessibilityDismissHighlight => 'Hinweis ausblenden';

  @override
  String get accessibilityNeedsAttention => 'Benötigt Aufmerksamkeit';

  @override
  String get profileJumpToTop => 'Nach oben';

  @override
  String get settingsWebsiteLabel => 'Webseite';

  @override
  String get settingsDonateLabel => 'Spenden';

  @override
  String get settingsSupportAxichat => 'Axichat unterstützen';

  @override
  String get settingsDonationDescription =>
      'Spenden helfen, Axichat zu pflegen und die Server zu betreiben.';

  @override
  String get settingsDonationDonated => 'Ich habe gespendet';

  @override
  String get settingsDonationThanks =>
      'Vielen Dank für deine Unterstützung von Axichat!';

  @override
  String get settingsDonationHidden =>
      'Du kannst weiterhin auf der Axichat-Website oder unter Einstellungen → Über → Spenden spenden.';

  @override
  String get profileFeedbackPromptTitle =>
      'Bitte hilf uns, Axichat zu verbessern';

  @override
  String get profileFeedbackReadAll => 'Wir lesen jedes Feedback.';

  @override
  String get profileFeedbackIssueQuestion =>
      'Gibt es etwas, das an Axichat nervt oder nicht funktioniert?';

  @override
  String get profileFeedbackFeatureQuestion =>
      'Gibt es Funktionen, die du gerne hinzugefügt hättest?';

  @override
  String get profileFeedbackAction => 'Feedback';

  @override
  String get profileFeedbackAlreadyResponded => 'Bereits geantwortet';

  @override
  String get profileFeedbackHide => 'Ausblenden';

  @override
  String get profileFeedbackDontAskAgain => 'Nicht mehr fragen';

  @override
  String get profileFeedbackAnswerPlaceholder => 'Feedback schreiben';

  @override
  String get profileFeedbackAnswerRequired =>
      'Beantworte vor dem Senden mindestens eine Frage.';

  @override
  String get profileFeedbackEmailSubject => 'Axichat-Feedback';

  @override
  String get profileFeedbackThankYou =>
      'Danke, dass du uns hilfst, Axichat zu verbessern!';

  @override
  String get profileFeedbackSendFailed =>
      'Feedback konnte nicht gesendet werden.';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      'Dies ist deine Jabber-ID. Sie besteht aus Benutzername und Domain und ist deine eindeutige Adresse im XMPP-Netzwerk.';

  @override
  String get profileResourceDescription =>
      'Dies ist deine XMPP-Ressource. Jedes Gerät hat eine eigene, daher kann dein Telefon einen anderen Status als dein Desktop haben.';

  @override
  String get profileStatusPlaceholder => 'Statusnachricht';

  @override
  String get profileArchives => 'Archive anzeigen';

  @override
  String get profileEditAvatar => 'Avatar bearbeiten';

  @override
  String get profileLinkedEmailAccounts => 'E-Mail-Konten';

  @override
  String get externalEmailAccountsTitle => 'Verbundene E-Mail-Konten';

  @override
  String get externalEmailAccountsDescription =>
      'Lies und verwalte deine vorhandenen E-Mails in Axichat.';

  @override
  String get externalEmailAccountsDeviceNotice =>
      'Verbinde jedes Konto auf jedem verwendeten Gerät separat.';

  @override
  String get externalEmailAccountsEmpty =>
      'Auf diesem Gerät sind keine externen E-Mail-Konten verbunden.';

  @override
  String get externalEmailAccountAdd => 'E-Mail-Konto verbinden';

  @override
  String get externalEmailAccountUpdatePassword =>
      'Kontoeinstellungen bearbeiten';

  @override
  String get externalEmailAccountAddressLabel => 'E-Mail-Adresse';

  @override
  String get externalEmailAccountAppPasswordLabel => 'App-Passwort';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      'Erstelle in den Sicherheitseinstellungen deines E-Mail-Anbieters ein App-Passwort. Dein normales Kontopasswort funktioniert möglicherweise nicht.';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      'Aktiviere für Gmail die Bestätigung in zwei Schritten und erstelle in den Sicherheitseinstellungen deines Google-Kontos ein 16-stelliges App-Passwort für Axichat.';

  @override
  String get externalEmailAccountStatusConnected => 'Verbunden';

  @override
  String get externalEmailAccountStatusAuthenticationRequired =>
      'Anmeldung erforderlich';

  @override
  String get externalEmailAccountRemoveTitle =>
      'E-Mail-Konto von diesem Gerät entfernen?';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat stellt auf diesem Gerät keine Verbindung mehr zu $account her. Bereits in Axichat importierte E-Mails bleiben in deinem lokalen Verlauf. Das Postfach beim Anbieter und die Verbindungen auf deinen anderen Geräten bleiben unverändert.';
  }

  @override
  String get externalEmailAccountInvalidAddress =>
      'Gib eine gültige E-Mail-Adresse ein.';

  @override
  String get externalEmailAccountMissingPassword =>
      'Gib das vom Anbieter verlangte Passwort ein.';

  @override
  String get externalEmailAccountDuplicate =>
      'Dieses E-Mail-Konto ist bereits auf diesem Gerät verbunden.';

  @override
  String get externalEmailAccountPrincipalAddress =>
      'Verbinde ein anderes Konto als dein Axichat-Hauptkonto.';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      'Der Anbieter hat die Anmeldung abgelehnt. Prüfe Anmeldename, Passwort und die Einrichtungsanleitung des Anbieters.';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat konnte dieses E-Mail-Konto nicht einrichten. Prüfe die Einstellungen des Anbieters und versuche es erneut.';

  @override
  String get externalEmailAccountUnavailable =>
      'Das Verbinden externer E-Mail-Konten ist derzeit nicht verfügbar.';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return 'Empfangen bei $mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return 'Empfangen bei $mailbox · Antwort von $sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return 'Über $mailbox empfangen';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      'Der Versand über dieses Postfach ist derzeit nicht verfügbar. Sie können Ihr Hauptkonto in einem separaten Chat verwenden.';

  @override
  String get chatExternalMailboxUpgrade => 'Tarif upgraden';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return 'Nur gesendete Nachrichten · Verbinde $mailbox auf diesem Gerät, um eingehende E-Mails und den Verlauf zu erhalten.';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return 'Bei $mailbox empfangene E-Mails können mit diesem Tarif nur gelesen werden.';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return 'Von $principal antworten';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return 'Verbinde $sender erneut, um diesen Entwurf zu senden, oder wechsle zu $principal.';
  }

  @override
  String get profileBlocklistTitle => 'Blockliste';

  @override
  String get profileChangePassword => 'Passwort ändern';

  @override
  String get profileDeleteAccount => 'Konto löschen';

  @override
  String profileExportActionLabel(Object label) {
    return '$label exportieren';
  }

  @override
  String get profileExportXmppMessagesLabel => 'XMPP-Nachrichten';

  @override
  String get profileExportXmppContactsLabel => 'XMPP-Kontakte';

  @override
  String get profileExportEmailMessagesLabel => 'E-Mails (.eml)';

  @override
  String get profileExportEmailContactsLabel => 'E-Mail-Kontakte';

  @override
  String profileExportShareText(Object label) {
    return 'Axichat-Export: $label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Axichat-$label-Export';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return '$label-Export gespeichert.';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return 'Keine $label zum Exportieren.';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return '$label konnte nicht exportiert werden.';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return 'Der Export für $label ist zu groß, um auf diesem Gerät gespeichert zu werden.';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return '$label-Export mit Warnungen gespeichert. Einige E-Mail-Inhalte oder Anhänge wurden nicht eingeschlossen; siehe warnings.txt in der ZIP-Datei.';
  }

  @override
  String get profileMessageExportWarningTitle => 'Nachrichten exportieren';

  @override
  String get profileMessageExportWarningMessage =>
      'Nachrichtenexporte sind unverschlüsselt und können von anderen Apps oder Cloud-Diensten gelesen werden.';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return 'Teilen ist auf dieser Plattform nicht verfügbar. $label-Export gespeichert unter $path.';
  }

  @override
  String get profileExportCopyPathAction => 'Pfad kopieren';

  @override
  String get profileExportPathCopiedMessage =>
      'Exportpfad in die Zwischenablage kopiert.';

  @override
  String get profileExportFormatTitle => 'Exportformat auswählen';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle =>
      'Funktioniert mit den meisten Adressbüchern.';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle => 'Standard-Visitenkarten.';

  @override
  String get profileExportCsvHeaderName => 'Name';

  @override
  String get profileExportCsvHeaderAddress => 'Adresse';

  @override
  String get profileExportContactsFilenameFallback => 'kontakte';

  @override
  String get termsAcceptLabel => 'Ich akzeptiere die Geschäftsbedingungen';

  @override
  String get termsAgreementPrefix => 'Du stimmst unseren ';

  @override
  String get termsAgreementTerms => 'Bedingungen';

  @override
  String get termsAgreementAnd => ' und ';

  @override
  String get termsAgreementPrivacy => 'Datenschutz';

  @override
  String get termsAgreementError =>
      'Du musst die Geschäftsbedingungen akzeptieren';

  @override
  String get commonContinue => 'Weiter';

  @override
  String get commonDelete => 'Löschen';

  @override
  String get commonSave => 'Speichern';

  @override
  String get commonRetry => 'Erneut versuchen';

  @override
  String get commonRemove => 'Entfernen';

  @override
  String get commonSend => 'Senden';

  @override
  String get commonDismiss => 'Schließen';

  @override
  String get settingsButtonLabel => 'Einstellungen';

  @override
  String get settingsSectionAccount => 'Konto';

  @override
  String get settingsSectionData => 'Daten';

  @override
  String get settingsSectionImportant => 'Wichtig';

  @override
  String get settingsSectionAppearance => 'Erscheinungsbild';

  @override
  String get settingsSectionNotifications => 'Benachrichtigungen';

  @override
  String get settingsSectionSecurity => 'Sicherheit';

  @override
  String get settingsSyncStatusNotSynced => 'Nicht synchronisiert';

  @override
  String get settingsSaveStatusNotSaved => 'Nicht gespeichert';

  @override
  String get settingsSyncStatusDeviceOnly => 'Nur dieses Gerät';

  @override
  String get settingsSyncStatusSyncing => 'Synchronisieren';

  @override
  String settingsOverridesList(Object chats) {
    return 'Chats mit einer abweichenden Einstellung: $chats';
  }

  @override
  String get settingsOverridesResetAll => 'Chat-Ausnahmen zurücksetzen';

  @override
  String get settingsSyncFailureMessage =>
      'Einstellung lokal gespeichert, aber Synchronisierung fehlgeschlagen.';

  @override
  String get settingsLanguage => 'Sprache';

  @override
  String get settingsThemeMode => 'Designmodus';

  @override
  String get settingsThemeModeSystem => 'Systemmodus';

  @override
  String get settingsThemeModeLight => 'Hell';

  @override
  String get settingsThemeModeDark => 'Dunkel';

  @override
  String get settingsColorScheme => 'Farbschema';

  @override
  String get settingsAppIcon => 'App-Symbol';

  @override
  String get settingsAppIconWhiteOnBlack => 'Weiß auf Schwarz';

  @override
  String get settingsAppIconBlackOnWhite => 'Schwarz auf Weiß';

  @override
  String get settingsAppIconChangeFailure =>
      'Das App-Symbol konnte nicht geändert werden.';

  @override
  String get settingsMessageAlignment => 'Nachrichtenausrichtung';

  @override
  String get settingsMessageAlignmentAlternating => 'Links und rechts';

  @override
  String get settingsMessageAlignmentLeft => 'Alle links';

  @override
  String get settingsMessageTextSize => 'Nachrichtentextgröße';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => 'Bunte Avatare';

  @override
  String get settingsColorfulAvatarsDescription =>
      'Erzeuge unterschiedliche Hintergrundfarben für jeden Avatar.';

  @override
  String get settingsLowMotion => 'Bewegung reduzieren';

  @override
  String get settingsLowMotionDescription =>
      'Pausiert dekorative Animationen und berücksichtigt die Systemeinstellung.';

  @override
  String get settingsSyncNotices => 'Fortschrittsanzeigen unten links';

  @override
  String get settingsSyncNoticesDescription =>
      'Status der Hintergrundsynchronisierung. Hinweise zu Verschlüsselung und Aktionen bleiben sichtbar.';

  @override
  String get settingsSyncNoticesAll => 'Alle anzeigen';

  @override
  String get settingsSyncNoticesErrors => 'Nur Fehler';

  @override
  String get settingsSyncNoticesHidden => 'Alle ausblenden';

  @override
  String get settingsSectionChats => 'Chat-Einstellungen';

  @override
  String get settingsSectionEmail => 'E-Mail-Einstellungen';

  @override
  String get settingsSectionAbout => 'Info';

  @override
  String get settingsAboutAxichat => 'Über Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\nDieses Programm ist freie Software: Du kannst es unter den Bedingungen der GNU Affero General Public License, wie von der Free Software Foundation veröffentlicht, entweder Version 3 der Lizenz oder (nach deiner Wahl) jede spätere Version weitergeben und/oder verändern.\n\nDieses Programm wird in der Hoffnung verteilt, dass es nützlich sein wird, jedoch OHNE JEDE GEWÄHRLEISTUNG; sogar ohne die implizite Gewährleistung der MARKTGÄNGIGKEIT oder EIGNUNG FÜR EINEN BESTIMMTEN ZWECK. Weitere Details findest du in der GNU Affero General Public License.\n\nDu solltest eine Kopie der GNU Affero General Public License zusammen mit diesem Programm erhalten haben. Falls nicht, siehe <https://www.gnu.org/licenses/>.';

  @override
  String get settingsTermsLabel => 'Nutzungsbedingungen';

  @override
  String get settingsPrivacyLabel => 'Datenschutz';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications =>
      'Alle Benachrichtigungen stummschalten';

  @override
  String get settingsMuteAllNotificationsDescription =>
      'Chat- und E-Mail-Benachrichtigungen auf diesem Gerät ausschalten.';

  @override
  String get settingsMuteChatNotifications =>
      'Chat-Benachrichtigungen stummschalten';

  @override
  String get settingsMuteChatNotificationsDescription =>
      'Keine Chatnachrichten-Benachrichtigungen auf diesem Gerät mehr erhalten.';

  @override
  String get settingsMuteEmailNotifications =>
      'E-Mail-Benachrichtigungen stummschalten';

  @override
  String get settingsMuteEmailNotificationsDescription =>
      'Keine E-Mail-Nachrichtenbenachrichtigungen auf diesem Gerät mehr erhalten.';

  @override
  String get settingsMuteNotifications => 'Benachrichtigungen stummschalten';

  @override
  String get settingsMuteNotificationsDescription =>
      'Keine Nachrichtenbenachrichtigungen mehr erhalten.';

  @override
  String get settingsNotificationPreviews => 'Benachrichtigungsvorschau';

  @override
  String get settingsNotificationPreviewsDescription =>
      'Nachrichteninhalt in Benachrichtigungen und auf dem Sperrbildschirm anzeigen.';

  @override
  String get settingsChatReadReceipts => 'Lesebestätigungen für Chats senden';

  @override
  String get settingsChatReadReceiptsDescription =>
      'Wenn aktiviert, sendet das Öffnen eines Chats bei aktiver App Lesebestätigungen für sichtbare Nachrichten.';

  @override
  String get settingsChatSendOnEnter => 'Chat-Nachrichten mit Enter senden';

  @override
  String get settingsChatSendOnEnterDescription =>
      'Wenn aktiviert, sendet Enter Chat-Nachrichten. Umschalt+Enter fügt eine neue Zeile ein.';

  @override
  String get settingsEmailReadReceipts =>
      'Lesebestätigungen für E-Mails senden';

  @override
  String get settingsEmailReadReceiptsDescription =>
      'Wenn aktiviert, sendet das Öffnen eines E-Mail-Chats bei aktiver App Lesebestätigungen (MDNs) für sichtbare Nachrichten.';

  @override
  String get settingsEmailSenderDisplayName => 'E-Mail-Absendername';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      'Der Name, den Empfänger im Von-Feld sehen können. Deine E-Mail-Adresse wird dadurch nicht geändert.';

  @override
  String get externalEmailSenderNameDefaultHint =>
      'Leer lassen, um nur die E-Mail-Adresse als Absender zu verwenden.';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return 'Gespeicherter Absendername: $displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => 'Nur E-Mail-Adresse';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return 'Bevorzugt: $displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => 'Bearbeiten';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle => 'E-Mail-Absendername';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      'Wähle den Absendernamen für ausgehende E-Mails.';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => 'Vollständiger Name';

  @override
  String get settingsEmailSenderDisplayNameReset =>
      'Standard der Adresse verwenden';

  @override
  String get settingsEmailSenderDisplayNameInvalid =>
      'Gib einen Absendernamen ein.';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return 'Der Absendername darf höchstens $max $unit lang sein.';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure =>
      'Der Absendername konnte nicht aktualisiert werden. Versuche es erneut.';

  @override
  String get settingsEmailSenderDisplayNameReadFailure =>
      'Der gespeicherte Absendername konnte nicht geladen werden.';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      'Das Speichern konnte nicht bestätigt werden. Aktualisiere die Ansicht, um den gespeicherten Namen zu prüfen.';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => 'Nicht angewendet';

  @override
  String get settingsEmailSendOnEnter => 'E-Mail-Nachrichten mit Enter senden';

  @override
  String get settingsEmailSendOnEnterDescription =>
      'Wenn aktiviert, sendet Enter E-Mail-Nachrichten. Umschalt+Enter fügt eine neue Zeile ein.';

  @override
  String get settingsEmailSendConfirmation =>
      'Vor dem Senden von E-Mails bestätigen';

  @override
  String get settingsEmailSendConfirmationDescription =>
      'Vor jedem E-Mail-Versand eine Prüfung mit Empfängern und Inhalt anzeigen.';

  @override
  String get settingsEmailComposerWatermark => '„Sent from Axichat“ hinzufügen';

  @override
  String get settingsEmailComposerWatermarkDescription =>
      'Beginne neue E-Mails mit einem Text, den du ändern oder entfernen kannst.';

  @override
  String get settingsTypingIndicators => 'Tippanzeigen senden';

  @override
  String get settingsTypingIndicatorsDescription =>
      'Lässt andere im Chat sehen, wenn du tippst.';

  @override
  String get authCustomServerTitle => 'Eigener Server';

  @override
  String get authCustomServerDescription =>
      'Wähle die Kontodomäne. Leer lassen, um axi.im zu verwenden. Für einen eigenen Server gib seine Domäne ein; die Einrichtungsschritte stehen unter https://github.com/axichat/selfhost.';

  @override
  String get authCustomServerSignupDescription =>
      'Gib die Domäne des eigenen Servers ein, auf dem du dich registrieren möchtest. Eigene Server müssen mit https://github.com/axichat/selfhost eingerichtet sein, bevor diese App dort Konten erstellen kann.';

  @override
  String get authCustomServerLinkAccounts =>
      'Um ein bestehendes Chat- oder E-Mail-Konto zu nutzen, melde dich bei Axichat an. Öffne dann Einstellungen → Konto und wähle Bestehende Chatkonten verbinden oder Bestehende E-Mail-Konten verbinden.';

  @override
  String get authCustomServerDomainOrIp => 'Domäne oder IP';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => 'DNS verwenden';

  @override
  String get authCustomServerUseSrv => 'SRV verwenden';

  @override
  String get authCustomServerRequireDnssec => 'DNSSEC erzwingen';

  @override
  String get authCustomServerXmppHostPlaceholder => 'XMPP-Host (optional)';

  @override
  String get authCustomServerPortPlaceholder => 'Portnummer';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'SMTP-Host (optional)';

  @override
  String get authCustomServerImapHostPlaceholder => 'IMAP-Host (optional)';

  @override
  String get authCustomServerApiPortPlaceholder => 'API-Port';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      'E-Mail-Provisioning-URL (optional)';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder =>
      'Öffentlicher E-Mail-Token (optional)';

  @override
  String get authCustomServerReset => 'Auf axi.im zurücksetzen';

  @override
  String get authCustomServerOpenSettings =>
      'Eigene Servereinstellungen öffnen';

  @override
  String get authCustomServerAdvancedHint =>
      'Erweiterte Serveroptionen bleiben verborgen, bis du auf das Benutzernamen-Suffix tippst.';

  @override
  String get authUnregisterTitle => 'Abmelden';

  @override
  String get authUnregisterConfirmTitle => 'Konto löschen?';

  @override
  String get authUnregisterConfirmMessage =>
      'Dadurch werden dein Konto und lokale Daten dauerhaft gelöscht. Das kann nicht rückgängig gemacht werden.';

  @override
  String get authUnregisterConfirmAction => 'Konto löschen';

  @override
  String get authUnregisterProgressLabel => 'Warten auf Kontolöschung';

  @override
  String get authPasswordPlaceholder => 'Passwort';

  @override
  String get authPasswordCurrentPlaceholder => 'Altes Passwort';

  @override
  String get authPasswordNewPlaceholder => 'Neues Passwort';

  @override
  String get authPasswordConfirmNewPlaceholder => 'Neues Passwort bestätigen';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      'Dieses Konto nutzt ein geräteverwaltetes Passwort. Auf diesem Gerät ist das aktuelle Passwort zum Ändern nicht erforderlich.';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      'Dieses Konto nutzt ein geräteverwaltetes Passwort. Axichat verwendet es automatisch, um die Löschung zu bestätigen.';

  @override
  String get authChangePasswordProgressLabel => 'Warten auf Passwortänderung';

  @override
  String get authLogoutTitle => 'Abmelden';

  @override
  String get authLogoutNormal => 'Abmelden';

  @override
  String get authLogoutNormalDescription => 'Von diesem Konto abmelden.';

  @override
  String get authLogoutInProgressDescription =>
      'Abmeldung wird abgeschlossen. Bitte warten.';

  @override
  String get authLogoutBurn => 'Konto löschen';

  @override
  String get authLogoutBurnDescription =>
      'Abmelden und lokale Daten für dieses Konto löschen.';

  @override
  String get chatAttachmentBlockedTitle => 'Anhang blockiert';

  @override
  String get chatEmailImageBlockedLabel => 'Bilder blockiert';

  @override
  String get chatEmailImageFailedLabel => 'Bild fehlgeschlagen';

  @override
  String get chatEmailLoadImagesButton => 'Bilder laden';

  @override
  String get chatEmailInteractiveContentBlockedLabel =>
      'Interaktive Inhalte aus Sicherheitsgründen blockiert';

  @override
  String get chatEmailUnblockInteractiveContentButton => 'Entsperren';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return 'Am $timestamp schrieb $sender:';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender schrieb:';
  }

  @override
  String get chatEmailExpandQuoted => 'Zitierten Text einblenden';

  @override
  String get chatEmailCollapseQuoted => 'Zitierten Text ausblenden';

  @override
  String get chatEmailViewOriginalButton => 'Original anzeigen';

  @override
  String get chatEmailViewingOriginalButton => 'Original wird angezeigt';

  @override
  String get chatEmailOriginalContentConfirmTitle =>
      'Original-E-Mail anzeigen?';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      'Beim Anzeigen der Original-E-Mail wird das rohe HTML des Absenders verwendet. Axichat blockiert weiterhin Skripte und Remote-Bilder folgen deiner Bilder-Einstellung, aber Links und Remote-Inhalte können Tracking oder unsichere Ziele offenlegen.';

  @override
  String get chatEmailInlineImagesUnsupportedLabel =>
      'Einige eingebettete E-Mail-Bilder können nicht angezeigt werden.';

  @override
  String get chatAttachmentBlockedDescription =>
      'Lade Anhänge von unbekannten Kontakten nur, wenn du ihnen vertraust. Wir rufen ihn ab, sobald du zustimmst.';

  @override
  String get chatAttachmentLoad => 'Anhang laden';

  @override
  String get chatAttachmentUnavailable => 'Anhang nicht verfügbar';

  @override
  String get chatAttachmentSendFailed => 'Anhang konnte nicht gesendet werden.';

  @override
  String get chatAttachmentRetryUpload => 'Upload wiederholen';

  @override
  String get chatAttachmentRemoveAttachment => 'Anhang entfernen';

  @override
  String get chatAttachmentStatusUploading => 'Anhang wird hochgeladen…';

  @override
  String get chatAttachmentStatusQueued => 'Warten auf Versand';

  @override
  String get chatAttachmentStatusFailed => 'Upload fehlgeschlagen';

  @override
  String get chatAttachmentLoading => 'Anhang wird geladen';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return 'Lade $percent';
  }

  @override
  String get chatAttachmentDownload => 'Anhang herunterladen';

  @override
  String get commonDownload => 'Herunterladen';

  @override
  String get chatAttachmentPreview => 'Vorschau';

  @override
  String get attachmentPreviewUnavailable =>
      'Für diese Datei ist keine Vorschau verfügbar.';

  @override
  String get chatAttachmentDownloadAndPreview =>
      'Anhang herunterladen und Vorschau anzeigen';

  @override
  String get chatAttachmentDownloadAndOpen => 'Anhang herunterladen und öffnen';

  @override
  String get chatAttachmentDownloadAndSave =>
      'Anhang herunterladen und speichern';

  @override
  String get chatAttachmentDownloadAndShare =>
      'Anhang herunterladen und teilen';

  @override
  String get chatAttachmentExportTitle => 'Anhang speichern?';

  @override
  String get chatAttachmentExportMessage =>
      'Dies kopiert den Anhang in den gemeinsamen Speicher. Exporte sind unverschlüsselt und können von anderen Apps gelesen werden. Fortfahren?';

  @override
  String get chatAttachmentExportConfirm => 'Speichern';

  @override
  String get chatAttachmentExportCancel => 'Abbrechen';

  @override
  String get chatMediaMetadataWarningTitle =>
      'Medien können Metadaten enthalten';

  @override
  String get chatMediaMetadataWarningMessage =>
      'Fotos und Videos können Standort- und Gerätedaten enthalten. Trotzdem fortfahren?';

  @override
  String get chatNotificationPreviewOptionInherit =>
      'App-Einstellung verwenden';

  @override
  String get chatNotificationPreviewOptionShow => 'Vorschau immer anzeigen';

  @override
  String get chatNotificationPreviewOptionHide => 'Vorschau immer verbergen';

  @override
  String get chatNotificationBehaviorOptionInherit => 'Global übernehmen';

  @override
  String get chatNotificationBehaviorOptionMute => 'Diesen Chat stummschalten';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify =>
      'Diesen Chat immer benachrichtigen';

  @override
  String chatSettingInheritOption(Object value) {
    return 'Übernehmen ($value)';
  }

  @override
  String get chatSettingStateOn => 'An';

  @override
  String get chatSettingStateOff => 'Aus';

  @override
  String get chatAttachmentUnavailableDevice =>
      'Anhang ist auf diesem Gerät nicht mehr verfügbar';

  @override
  String get chatAttachmentInvalidLink => 'Ungültiger Anhang-Link';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return 'Konnte $target nicht öffnen';
  }

  @override
  String get chatAttachmentTypeMismatchTitle => 'Typkonflikt beim Anhang';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return 'Dieser Anhang gibt sich als $declared aus, die Datei sieht jedoch wie $detected aus. Das Öffnen kann unsicher sein. Trotzdem fortfahren?';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => 'Trotzdem öffnen';

  @override
  String get chatAttachmentHighRiskTitle => 'Potenziell unsichere Datei';

  @override
  String get chatAttachmentHighRiskMessage =>
      'Dieser Dateityp kann beim Öffnen gefährlich sein. Wir empfehlen, die Datei zu speichern und vor dem Öffnen zu prüfen. Trotzdem fortfahren?';

  @override
  String get chatAttachmentUnknownSize => 'Unbekannte Größe';

  @override
  String get chatAttachmentOnThisDevice => 'Auf diesem Gerät';

  @override
  String get chatAttachmentNotDownloadedYet => 'Noch nicht heruntergeladen';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message (Datei: $fileName)';
  }

  @override
  String get chatAttachmentMenuHint => 'Menü für Aktionen öffnen.';

  @override
  String get accessibilityActionsLabel => 'Bedienungshilfen-Aktionen';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return 'Bedienungshilfen-Aktionen ($shortcut)';
  }

  @override
  String get shorebirdUpdateAvailable =>
      'Update verfügbar: abmelden und die App neu starten';

  @override
  String get updatePromptTitle => 'Update verfügbar';

  @override
  String get updatePromptStoreMessage =>
      'Eine neuere Version von Axichat ist verfügbar. Aktualisiere jetzt, um die neueste Version zu installieren.';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'Version $version von Axichat ist verfügbar. Aktualisiere jetzt, um die neueste Version zu installieren.';
  }

  @override
  String get updatePromptPatchReadyTitle => 'Patch bereit';

  @override
  String get updatePromptPatchReadyMessage =>
      'Der neueste Axichat-Patch ist bereit. Starte die App neu, um ihn anzuwenden.';

  @override
  String get updateStatusStoreAvailable => 'Update verfügbar';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return 'Update verfügbar: v$version';
  }

  @override
  String get updateStatusPatchReady =>
      'Patch bereit: App neu starten, um ihn anzuwenden';

  @override
  String get updateStatusInProgress => 'Aktualisierung läuft.';

  @override
  String get updateActionShowStatus => 'Aktualisierungsstatus anzeigen';

  @override
  String get updateActionUpdate => 'Aktualisieren';

  @override
  String get updateActionLater => 'Später';

  @override
  String get updateActionOk => 'OK';

  @override
  String get updateActionFailed => 'Update konnte nicht gestartet werden.';

  @override
  String get updateActionOpenFailed =>
      'Update-Seite konnte nicht geöffnet werden.';

  @override
  String get updateActionDeclined => 'Update wurde abgelehnt.';

  @override
  String get calendarEditTaskTitle => 'Aufgabe bearbeiten';

  @override
  String get calendarEditUnsavedChangesTitle => 'Ungespeicherte Änderungen';

  @override
  String get calendarEditUnsavedChangesMessage =>
      'Änderungen vor dem Schließen dieser Aufgabe speichern?';

  @override
  String get calendarEditDiscardChanges => 'Verwerfen';

  @override
  String get calendarDateTimeLabel => 'Datum & Uhrzeit';

  @override
  String get calendarSelectDate => 'Datum auswählen';

  @override
  String get calendarSelectTime => 'Uhrzeit auswählen';

  @override
  String get calendarDurationLabel => 'Dauer';

  @override
  String get calendarSelectDuration => 'Dauer auswählen';

  @override
  String get calendarCriticalPathRepeatConflict =>
      'Aufgaben in einer kritischen Abfolge können sich nicht wiederholen. Deaktiviere die Wiederholung oder entferne die Aufgabe aus allen aktiven Abfolgen.';

  @override
  String get calendarAddToCriticalPath => 'Zur kritischen Abfolge hinzufügen';

  @override
  String get calendarNoCriticalPathMembership => 'In keiner kritischen Abfolge';

  @override
  String get calendarGuestTitle => 'Gastkalender';

  @override
  String get calendarGuestBanner => 'Gastmodus - keine Synchronisierung';

  @override
  String get calendarGuestModeLabel => 'Gastmodus';

  @override
  String get calendarGuestModeDescription =>
      'Melden Sie sich an, um Aufgaben zu synchronisieren und Erinnerungen zu aktivieren.';

  @override
  String get calendarNoTasksForDate => 'Keine Aufgaben für dieses Datum';

  @override
  String get calendarTapToCreateTask =>
      'Tippen Sie auf +, um eine Aufgabe zu erstellen';

  @override
  String get calendarQuickStats => 'Schnellübersicht';

  @override
  String get calendarDueReminders => 'Fällige Erinnerungen';

  @override
  String get calendarNextTaskLabel => 'Nächste Aufgabe';

  @override
  String get calendarNone => 'Keine';

  @override
  String get calendarViewLabel => 'Ansicht';

  @override
  String get calendarViewDay => 'Tag';

  @override
  String get calendarBackToDayView => 'Zurück zur Tagesansicht';

  @override
  String get calendarViewWeek => 'Woche';

  @override
  String get calendarViewMonth => 'Monat';

  @override
  String get calendarPreviousDate => 'Vorheriges Datum';

  @override
  String get calendarNextDate => 'Nächstes Datum';

  @override
  String calendarPreviousUnit(Object unit) {
    return 'Vorheriger $unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return 'Nächster $unit';
  }

  @override
  String get calendarToday => 'Heute';

  @override
  String get calendarUndo => 'Rückgängig';

  @override
  String get calendarRedo => 'Wiederholen';

  @override
  String get calendarOpeningCreator => 'Aufgabenerstellung wird geöffnet ...';

  @override
  String calendarWeekOf(Object date) {
    return 'Woche vom $date';
  }

  @override
  String get calendarStatusCompleted => 'Abgeschlossen';

  @override
  String get calendarStatusOverdue => 'Überfällig';

  @override
  String get calendarStatusDueSoon => 'Bald fällig';

  @override
  String get calendarStatusPending => 'Ausstehend';

  @override
  String get calendarTaskCompletedMessage => 'Aufgabe abgeschlossen!';

  @override
  String get calendarTaskUpdatedMessage => 'Aufgabe aktualisiert!';

  @override
  String get calendarErrorTitle => 'Fehler';

  @override
  String get calendarErrorTaskNotFound => 'Aufgabe nicht gefunden';

  @override
  String get calendarErrorTitleEmpty => 'Titel darf nicht leer sein';

  @override
  String get calendarErrorTitleTooLong => 'Titel zu lang';

  @override
  String get calendarErrorDescriptionTooLong => 'Beschreibung zu lang';

  @override
  String get calendarErrorInputInvalid => 'Eingabe ungültig';

  @override
  String get calendarErrorAddFailed =>
      'Aufgabe konnte nicht hinzugefügt werden';

  @override
  String get calendarErrorUpdateFailed =>
      'Aufgabe konnte nicht aktualisiert werden';

  @override
  String get calendarErrorDeleteFailed =>
      'Aufgabe konnte nicht gelöscht werden';

  @override
  String get calendarErrorNetwork => 'Netzwerkfehler';

  @override
  String get calendarErrorStorage => 'Speicherfehler';

  @override
  String get calendarErrorUnknown => 'Unbekannter Fehler';

  @override
  String get commonConfirm => 'Bestätigen';

  @override
  String get commonOpen => 'Öffnen';

  @override
  String get commonSelect => 'Auswählen';

  @override
  String get commonExport => 'Exportieren';

  @override
  String get commonFavorite => 'Favorisieren';

  @override
  String get commonUnfavorite => 'Favorit entfernen';

  @override
  String get commonArchive => 'Archivieren';

  @override
  String get commonUnarchive => 'Aus Archiv holen';

  @override
  String get commonShow => 'Einblenden';

  @override
  String get chatMessageViewHtmlAction => 'HTML anzeigen';

  @override
  String get chatMessageShowTextAction => 'Text anzeigen';

  @override
  String get commonHide => 'Ausblenden';

  @override
  String get blocklistBlockUser => 'Benutzer blockieren';

  @override
  String get blocklistWaitingForUnblock => 'Warte auf Entsperrung';

  @override
  String get blocklistUnblockAll => 'Alle entsperren';

  @override
  String get blocklistUnblock => 'Entsperren';

  @override
  String get blocklistBlock => 'Blockieren';

  @override
  String get blocklistAddTooltip => 'Zur Blockliste hinzufügen';

  @override
  String get blocklistInvalidJid => 'Gib eine gültige Adresse ein.';

  @override
  String get blocklistBlockedStatus => 'Blockiert';

  @override
  String blocklistBlockFailed(Object address) {
    return 'Blockieren von $address fehlgeschlagen. Bitte später erneut versuchen.';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return 'Blockieren von $count Adressen fehlgeschlagen. Bitte später erneut versuchen.';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return 'Entsperren von $address fehlgeschlagen. Bitte später erneut versuchen.';
  }

  @override
  String blocklistBlocked(Object address) {
    return '$address blockiert.';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return '$count Adressen blockiert.';
  }

  @override
  String blocklistUnblocked(Object address) {
    return '$address entsperrt.';
  }

  @override
  String get blocklistChangeUnconfirmed =>
      'Die Änderung konnte nicht bestätigt werden. Prüfe die Blockierliste, sobald dieses Konto wieder verbunden ist.';

  @override
  String get blocklistBlockingUnsupported =>
      'Der Server unterstützt das Blockieren nicht.';

  @override
  String get blocklistUnblockingUnsupported =>
      'Der Server unterstützt das Entsperren nicht.';

  @override
  String get blocklistUnblockAllFailed =>
      'Benutzer konnten nicht entsperrt werden. Bitte später erneut versuchen.';

  @override
  String get blocklistUnblockAllSuccess => 'Alle entsperrt.';

  @override
  String get mucChangeNickname => 'Spitznamen ändern';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return 'Spitznamen ändern (aktuell: $current)';
  }

  @override
  String get mucLeaveRoom => 'Raum verlassen';

  @override
  String get mucLeaveRoomConfirmTitle => 'Raum verlassen?';

  @override
  String get mucLeaveRoomConfirmBody =>
      'Du verlässt diesen Raum, und er wird lokal geschlossen, bis du wieder beitrittst.';

  @override
  String get mucDestroyRoom => 'Raum löschen';

  @override
  String get mucDestroyRoomConfirmTitle => 'Raum löschen?';

  @override
  String get mucDestroyRoomConfirmBody =>
      'Dadurch wird der Raum für alle Mitglieder entfernt, auch für diejenigen, die offline sind.';

  @override
  String get mucNoMembers => 'Noch keine Mitglieder';

  @override
  String get mucInviteUsers => 'Benutzer einladen';

  @override
  String get mucSendInvites => 'Einladungen senden';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      'Nur 1:1-XMPP-Kontakte auf der Domain deines Kontos können in Räume eingeladen werden.';

  @override
  String get mucChangeNicknameTitle => 'Spitznamen ändern';

  @override
  String get mucEnterNicknamePlaceholder => 'Spitznamen eingeben';

  @override
  String get mucUpdateNickname => 'Aktualisieren';

  @override
  String get mucMembersTitle => 'Mitglieder';

  @override
  String get mucMemberListMayBeIncomplete =>
      'Diese Liste ist möglicherweise unvollständig. Einige Raummitglieder können vom Server oder durch deine Raumrolle ausgeblendet werden.';

  @override
  String get mucEditAvatar => 'Raum-Avatar bearbeiten';

  @override
  String get mucAvatarMenuDescription => 'Raummitglieder sehen diesen Avatar.';

  @override
  String get mucInviteUser => 'Benutzer einladen';

  @override
  String get mucSectionOwners => 'Eigentümer';

  @override
  String get mucSectionAdmins => 'Administratoren';

  @override
  String get mucSectionModerators => 'Moderatoren';

  @override
  String get mucSectionMembers => 'Mitglieder';

  @override
  String get mucSectionParticipants => 'Teilnehmer';

  @override
  String get mucSectionVisitors => 'Besucher';

  @override
  String get mucRoleOwner => 'Eigentümer';

  @override
  String get mucRoleAdmin => 'Administrator';

  @override
  String get mucRoleMember => 'Mitglied';

  @override
  String get mucRoleParticipant => 'Teilnehmer';

  @override
  String get mucRoleVisitor => 'Besucher';

  @override
  String get mucRoleModerator => 'Moderation';

  @override
  String get mucActionOpenChat => 'Chat öffnen';

  @override
  String get mucActionKick => 'Rauswerfen';

  @override
  String get mucActionBan => 'Sperren';

  @override
  String get mucActionMakeMember => 'Als Mitglied festlegen';

  @override
  String get mucActionMakeAdmin => 'Zum Admin machen';

  @override
  String get mucActionMakeOwner => 'Zum Besitzer machen';

  @override
  String get mucActionGrantModerator => 'Moderatorrechte vergeben';

  @override
  String get mucActionRevokeModerator => 'Moderatorrechte entziehen';

  @override
  String get chatsEmptyList => 'Noch keine Chats';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return '$chatTitle und die Nachrichten von diesem Gerät löschen? E-Mails werden auch aus deinem Postfach entfernt. Kopien auf anderen Geräten können erhalten bleiben.';
  }

  @override
  String get chatsDeleteMessagesOption => 'Nachrichten ebenfalls löschen';

  @override
  String get chatsDeleteSuccess => 'Chat gelöscht.';

  @override
  String get chatsExportNoContent => 'Kein Textinhalt zum Exportieren';

  @override
  String get chatsExportShareText => 'Chat-Export von Axichat';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return 'Chat mit $chatTitle';
  }

  @override
  String get chatsExportSuccess => 'Chat exportiert';

  @override
  String get chatsExportIncomplete => 'Export mit Warnungen gespeichert';

  @override
  String get chatsExportIncompleteMessage =>
      'Einige E-Mail-Inhalte oder Anhänge wurden nicht eingeschlossen; siehe warnings.txt in der ZIP-Datei.';

  @override
  String get chatsExportFailure => 'Chat kann nicht exportiert werden';

  @override
  String get chatExportWarningTitle => 'Chatverlauf exportieren';

  @override
  String get chatExportWarningMessage =>
      'Chat-Exporte sind unverschlüsselt und können von anderen Apps oder Cloud-Diensten gelesen werden.';

  @override
  String get chatsArchivedRestored => 'Chat wiederhergestellt';

  @override
  String get chatsArchivedHint =>
      'Chat archiviert (Einstellungen → Archivierte Chats)';

  @override
  String get chatsVisibleNotice => 'Chat ist wieder sichtbar';

  @override
  String get chatsHiddenNotice => 'Chat verborgen (über Filter einblenden)';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# ungelesene Nachrichten',
      one: '# ungelesene Nachricht',
      zero: 'Keine ungelesenen Nachrichten',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint => 'Drücken, um den Chat abzuwählen';

  @override
  String get chatsSemanticsSelectHint => 'Drücken, um den Chat auszuwählen';

  @override
  String get chatsSemanticsOpenHint => 'Drücken, um den Chat zu öffnen';

  @override
  String get chatsHideActions => 'Chat-Aktionen ausblenden';

  @override
  String get chatsShowActions => 'Chat-Aktionen anzeigen';

  @override
  String get chatsSelectedLabel => 'Chat ausgewählt';

  @override
  String get chatsSelectLabel => 'Chat auswählen';

  @override
  String get chatsExportFileLabel => 'Chats';

  @override
  String get chatSelectionExportEmptyTitle =>
      'Keine Nachrichten zum Exportieren';

  @override
  String get chatSelectionExportEmptyMessage =>
      'Chats mit Textinhalt auswählen';

  @override
  String get chatSelectionExportShareText => 'Chat-Exporte von Axichat';

  @override
  String get chatSelectionExportShareSubject => 'Axichat-Chat-Export';

  @override
  String get chatSelectionExportReadyTitle => 'Export gespeichert';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Chats gespeichert',
      one: '# Chat gespeichert',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => 'Export fehlgeschlagen';

  @override
  String get chatSelectionExportFailedMessage =>
      'Ausgewählte Chats können nicht exportiert werden';

  @override
  String get chatSelectionDeleteConfirmTitle => 'Chats löschen?';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '# Chats und ihre Nachrichten von diesem Gerät löschen? Dabei werden auch E-Mails aus deinem Postfach gelöscht. Kopien auf anderen Geräten können erhalten bleiben.',
      one:
          '1 Chat und seine Nachrichten von diesem Gerät löschen? Dabei werden auch E-Mails aus deinem Postfach gelöscht. Kopien auf anderen Geräten können erhalten bleiben.',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => 'Gruppenchat erstellen';

  @override
  String get chatsCreateGroupSuccess => 'Gruppenchat erstellt.';

  @override
  String get chatsCreateGroupFailure =>
      'Gruppenchat konnte nicht erstellt werden.';

  @override
  String get chatsCreateGroupAlreadyExists =>
      'Ein Gruppenchat mit diesem Namen existiert bereits.';

  @override
  String get chatsRefreshFailed => 'Synchronisierung fehlgeschlagen.';

  @override
  String get chatsRoomLabel => 'Raum';

  @override
  String get chatsCreateChatRoomTitle => 'Chatraum erstellen';

  @override
  String get chatsCreateChatRoomAction => 'Raum erstellen';

  @override
  String get chatsRoomNamePlaceholder => 'Raumname';

  @override
  String chatsRoomAccountHint(String account) {
    return 'Diese Gruppe verwendet $account. Verknüpfte Konten können keine Gruppen erstellen.';
  }

  @override
  String get chatsRoomNameRequiredError => 'Der Raumname darf nicht leer sein.';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return 'Raumnamen dürfen das Zeichen $character nicht enthalten.';
  }

  @override
  String get chatUnavailable => 'Dieser Chat ist nicht mehr verfügbar.';

  @override
  String get chatsArchiveTitle => 'Archiv';

  @override
  String get chatsArchiveEmpty => 'Noch keine archivierten Chats';

  @override
  String calendarTileNow(Object title) {
    return 'Jetzt: $title';
  }

  @override
  String calendarTileNext(Object title) {
    return 'Als Nächstes: $title';
  }

  @override
  String get calendarTileNone => 'Keine anstehenden Aufgaben';

  @override
  String get calendarViewDayShort => 'T';

  @override
  String get calendarViewWeekShort => 'W';

  @override
  String get calendarViewMonthShort => 'M';

  @override
  String get calendarShowCompleted => 'Abgeschlossene anzeigen';

  @override
  String get calendarHideCompleted => 'Abgeschlossene ausblenden';

  @override
  String get rosterAddTooltip => 'Zum Adressbuch hinzufügen';

  @override
  String get rosterAddLabel => 'Kontakt';

  @override
  String get rosterAddTitle => 'Kontakt hinzufügen';

  @override
  String rosterAddedToContacts(Object user) {
    return '$user zu Kontakten hinzugefügt.';
  }

  @override
  String get rosterEmpty => 'Noch keine Kontakte';

  @override
  String get rosterCompose => 'Verfassen';

  @override
  String rosterRemoveConfirm(Object jid) {
    return '$jid aus Kontakten entfernen?';
  }

  @override
  String get rosterInvitesEmpty => 'Noch keine Einladungen';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return 'Einladung von $jid ablehnen?';
  }

  @override
  String get rosterAddContactTooltip => 'Kontakt hinzufügen';

  @override
  String get contactsDisplayNameLabel => 'Anzeigename';

  @override
  String get contactsNewLabel => 'Neu';

  @override
  String get contactsLocalOnlyLabel => 'Nur auf diesem Gerät';

  @override
  String get contactsNoLongerAvailable =>
      'Dieser Kontakt ist nicht mehr verfügbar.';

  @override
  String get contactsLoadFailed => 'Kontakte konnten nicht geladen werden.';

  @override
  String get contactsDetailsLoadFailed =>
      'Die Kontaktdaten konnten nicht geladen werden.';

  @override
  String get contactsDetailsSectionTitle => 'Einzelheiten';

  @override
  String get contactsFolderRoutingDetailLabel => 'Gehört in';

  @override
  String get contactsAddressLabel => 'Adresse';

  @override
  String get contactsShowAll => 'Alle Kontakte anzeigen';

  @override
  String get contactsStoredLabel => 'Gespeichert';

  @override
  String get contactsChatContactLabel => 'Chat-Kontakt';

  @override
  String get contactsEmailContactLabel => 'E-Mail-Kontakt';

  @override
  String get contactsMessagesLabel => 'Nachrichten';

  @override
  String get contactsEmailLabel => 'E-Mail';

  @override
  String get contactsMessagesNameLabel => 'Name für Nachrichten';

  @override
  String get contactsEmailNameLabel => 'E-Mail-Name';

  @override
  String get contactsGivenNameLabel => 'Vorname';

  @override
  String get contactsAdditionalNameLabel => 'Zweiter Vorname';

  @override
  String get contactsFamilyNameLabel => 'Nachname';

  @override
  String get contactsPrefixLabel => 'Präfix';

  @override
  String get contactsSuffixLabel => 'Suffix';

  @override
  String get contactsNicknameLabel => 'Spitzname';

  @override
  String get contactsOrganizationLabel => 'Organisation';

  @override
  String get contactsBirthdayLabel => 'Geburtstag';

  @override
  String get contactsAnniversaryLabel => 'Jahrestag';

  @override
  String get contactsEmailsLabel => 'E-Mail-Adressen';

  @override
  String get contactsXmppAddressesLabel => 'Chat-Adressen';

  @override
  String get contactsPhonesLabel => 'Telefonnummern';

  @override
  String get contactsUrlsLabel => 'Webseiten';

  @override
  String get contactsPostalAddressesLabel => 'Adressen';

  @override
  String get contactsNoteLabel => 'Notizen';

  @override
  String get contactsOnePerLineHint => 'Eine pro Zeile';

  @override
  String get contactsDateValueHint => 'JJJJ-MM-TT';

  @override
  String get contactsOpenChat => 'Chat öffnen';

  @override
  String get contactsComposeEmail => 'E-Mail verfassen';

  @override
  String get contactsEmailUnavailableLabel =>
      'E-Mail ist derzeit nicht verfügbar.';

  @override
  String get contactsRemoveContactLabel => 'Kontakt entfernen';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return '$jid aus Kontakten entfernen?';
  }

  @override
  String get contactsRemoveXmppLabel => 'Chat-Kontakt entfernen';

  @override
  String get contactsRemoveEmailLabel => 'E-Mail-Kontakt entfernen';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return '$jid aus den E-Mail-Kontakten entfernen?';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => 'Gib eine gültige Adresse ein.';

  @override
  String get sessionCapabilityChat => 'Unterhaltung';

  @override
  String get sessionCapabilityEmail => 'E-Mail';

  @override
  String get sessionCapabilityStatusConnected => 'Verbunden';

  @override
  String get sessionCapabilityStatusConnecting => 'Verbindungsaufbau';

  @override
  String get sessionCapabilityStatusError => 'Fehler';

  @override
  String get sessionCapabilityStatusOffline => 'Nicht verbunden';

  @override
  String get sessionCapabilityStatusOff => 'Aus';

  @override
  String get sessionCapabilityStatusSyncing => 'Synchronisieren';

  @override
  String get emailSyncMessageSyncing => 'E-Mail wird synchronisiert...';

  @override
  String get emailSyncMessageConnecting =>
      'Verbindung zu E-Mail-Servern wird hergestellt...';

  @override
  String get emailSyncMessageDisconnected =>
      'Verbindung zu E-Mail-Servern getrennt.';

  @override
  String get emailSyncMessageGroupMembershipChanged =>
      'E-Mail-Gruppenmitgliedschaft geändert. Bitte öffne den Chat erneut.';

  @override
  String get emailSyncMessageHistorySyncing =>
      'E-Mail-Verlauf wird synchronisiert...';

  @override
  String get emailSyncMessageRetrying =>
      'E-Mail-Synchronisierung wird in Kürze erneut versucht...';

  @override
  String get emailSyncMessageRefreshing =>
      'E-Mail-Synchronisierung nach einer Unterbrechung wird aktualisiert…';

  @override
  String get emailSyncMessageRefreshFailed =>
      'E-Mail-Synchronisierung konnte nicht aktualisiert werden. Bitte die App neu öffnen.';

  @override
  String get authChangePasswordPending => 'Passwort wird aktualisiert...';

  @override
  String get authEndpointAdvancedHint => 'Erweiterte Optionen';

  @override
  String get authEndpointApiPortPlaceholder => 'API-Port';

  @override
  String get authEndpointDescription =>
      'XMPP-/SMTP-Endpunkte für dieses Konto konfigurieren.';

  @override
  String get authEndpointDomainPlaceholder => 'Domäne';

  @override
  String get authEndpointPortPlaceholder => 'Portnummer';

  @override
  String get authEndpointRequireDnssecLabel => 'DNSSEC erforderlich';

  @override
  String get authEndpointReset => 'Zurücksetzen';

  @override
  String get authEndpointSmtpHostPlaceholder => 'SMTP-Host';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => 'Endpoint-Konfiguration';

  @override
  String get authEndpointUseDnsLabel => 'DNS verwenden';

  @override
  String get authEndpointUseSrvLabel => 'SRV verwenden';

  @override
  String get authEndpointXmppHostPlaceholder => 'XMPP-Host';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => 'Abmeldung läuft...';

  @override
  String calendarAddTaskError(Object details) {
    return 'Aufgabe konnte nicht hinzugefügt werden: $details';
  }

  @override
  String get calendarBackToCalendar => 'Zurück zum Kalender';

  @override
  String get calendarLoadingMessage => 'Kalender wird geladen...';

  @override
  String get calendarCriticalPathAddTask => 'Aufgabe hinzufügen';

  @override
  String get calendarCriticalPathAddToTitle => 'Zum kritischen Pfad hinzufügen';

  @override
  String get calendarCriticalPathCreatePrompt =>
      'Erstelle einen kritischen Pfad, um zu beginnen';

  @override
  String get calendarCriticalPathDragHint =>
      'Aufgaben ziehen, um sie neu anzuordnen';

  @override
  String get calendarTaskDragShowcaseTitle => 'Aufgaben ziehen';

  @override
  String get calendarTaskDragShowcaseDescription =>
      'Ziehe Aufgaben in das Raster, um sie zu planen, in Listen, um sie zu verschieben oder neu anzuordnen, an die Bildschirmränder, um die Seite zu wechseln, oder in die untere Leiste, um die Ansicht zu wechseln.';

  @override
  String get calendarTaskDragHoldShowcaseTitle => 'Halten zum Ziehen';

  @override
  String get calendarTaskDragHoldShowcaseDescription =>
      'Halte eine Aufgabe, um sie zu ziehen.';

  @override
  String get calendarTaskDragGridDropTipTitle => 'Aufgabe planen';

  @override
  String get calendarTaskDragGridDropTipDescription =>
      'Lege sie im Raster ab, um die Aufgabe zu planen.';

  @override
  String get calendarTaskDragListDropTipTitle => 'Aufgabe verschieben';

  @override
  String get calendarTaskDragListDropTipDescription =>
      'Lege sie in einer Liste ab, um die Aufgabe zu verschieben oder neu anzuordnen.';

  @override
  String get calendarTaskDragPageEdgeTipTitle => 'Seite wechseln';

  @override
  String get calendarTaskDragPageEdgeTipDescription =>
      'Ziehe an den Rand des Rasters, um die Seite zu wechseln.';

  @override
  String get calendarTaskDragBottomBarTipTitle => 'Ansicht wechseln';

  @override
  String get calendarTaskDragBottomBarTipDescription =>
      'Ziehe zur unteren Leiste, um zwischen Zeitplan und Aufgabenlisten zu wechseln.';

  @override
  String get calendarCriticalPathEmptyTasks => 'Keine Aufgaben in diesem Pfad';

  @override
  String get calendarCriticalPathNameEmptyError => 'Name eingeben';

  @override
  String get calendarCriticalPathNamePlaceholder => 'Name des kritischen Pfads';

  @override
  String get calendarCriticalPathNamePrompt => 'Bezeichnung';

  @override
  String get calendarCriticalPathTaskOrderTitle => 'Aufgaben anordnen';

  @override
  String get calendarCriticalPathsAll => 'Alle Pfade';

  @override
  String get calendarCriticalPathsEmpty => 'Noch keine kritischen Pfade';

  @override
  String get calendarCriticalPathsNew => 'Neuer kritischer Pfad';

  @override
  String get calendarCriticalPathRenameTitle => 'Kritischen Pfad umbenennen';

  @override
  String get calendarCriticalPathDeleteTitle => 'Kritischen Pfad löschen';

  @override
  String get calendarCriticalPathsTitle => 'Kritische Pfade';

  @override
  String get calendarCriticalPathShareAction => 'Im Chat teilen';

  @override
  String get calendarCriticalPathShareTitle => 'Kritischen Pfad teilen';

  @override
  String get calendarCriticalPathShareSubtitle =>
      'Einen kritischen Pfad an einen Chat senden.';

  @override
  String get calendarCriticalPathShareTargetLabel => 'Teilen mit';

  @override
  String get calendarCriticalPathShareButtonLabel => 'Teilen';

  @override
  String get calendarCriticalPathShareMissingChats => 'Keine Chats verfügbar.';

  @override
  String get calendarCriticalPathShareMissingRecipient =>
      'Wähle einen Chat zum Teilen aus.';

  @override
  String get calendarCriticalPathShareMissingService =>
      'Kalenderfreigabe ist nicht verfügbar.';

  @override
  String get calendarCriticalPathShareFailed =>
      'Kritischer Pfad konnte nicht geteilt werden.';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks =>
      'Ein kritischer Pfad benötigt mindestens zwei verfügbare Aufgaben, bevor er geteilt werden kann.';

  @override
  String get calendarCriticalPathShareSuccess => 'Kritischer Pfad geteilt.';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$completed von $total Aufgaben in Reihenfolge abgeschlossen',
      one: '$completed von $total Aufgabe in Reihenfolge abgeschlossen',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint =>
      'Schließe Aufgaben in der angegebenen Reihenfolge ab, um voranzukommen.';

  @override
  String get calendarCriticalPathProgressLabel => 'Fortschritt';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => 'Fokussieren';

  @override
  String get calendarCriticalPathUnfocus => 'Fokus entfernen';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '\"$name\" ist fokussiert.';
  }

  @override
  String get calendarCriticalPathCompletedLabel => 'Abgeschlossen';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return 'Wird beim Speichern zu \"$name\" hinzugefügt';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return '\"$name\" erstellt und vorgemerkt';
  }

  @override
  String get calendarCriticalPathUnavailable =>
      'Kritische Pfade sind in dieser Ansicht nicht verfügbar.';

  @override
  String get calendarCriticalPathAddAfterSaveFailed =>
      'Aufgabe gespeichert, konnte aber keinem kritischen Pfad hinzugefügt werden.';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben zu \"$name\" hinzugefügt.',
      one: 'Zu \"$name\" hinzugefügt.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '\"$name\" erstellt und Aufgaben hinzugefügt.',
      one: '\"$name\" erstellt und Aufgabe hinzugefügt.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aufgaben konnten einem kritischen Pfad nicht hinzugefügt werden.',
      one: 'Aufgabe konnte einem kritischen Pfad nicht hinzugefügt werden.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aufgaben sind bereits in diesem kritischen Pfad.',
      one: 'Aufgabe ist bereits in diesem kritischen Pfad.',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed =>
      'Kritischer Pfad konnte nicht erstellt werden.';

  @override
  String get calendarTaskSearchTitle => 'Aufgaben suchen';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return 'Zu $name hinzufügen';
  }

  @override
  String get calendarTaskSearchSubtitle =>
      'Titel, Beschreibungen, Orte, Kategorien, Prioritäten und Fristen durchsuchen.';

  @override
  String get calendarTaskSearchAddToSubtitle =>
      'Tippe auf eine Aufgabe, um sie an die Reihenfolge des kritischen Pfads anzuhängen.';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt => 'Tippe, um Aufgaben zu suchen';

  @override
  String get calendarTaskSearchEmptyNoResults => 'Keine passenden Aufgaben';

  @override
  String get calendarTaskSearchEmptyHint =>
      'Verwende Filter wie title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => 'Geplant';

  @override
  String get calendarTaskSearchFilterUnscheduled => 'Ohne Termin';

  @override
  String get calendarTaskSearchFilterReminders => 'Erinnerungen';

  @override
  String get calendarTaskSearchFilterOpen => 'Offen';

  @override
  String get calendarTaskSearchFilterCompleted => 'Erledigt';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return 'Fällig $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return 'Überfällig · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return '\"$title\" löschen?';
  }

  @override
  String get calendarErrorTitleEmptyFriendly => 'Titel darf nicht leer sein';

  @override
  String get calendarExportFormatIcsSubtitle =>
      'Für Kalender-Clients verwenden';

  @override
  String get calendarExportFormatIcsTitle => 'ICS exportieren';

  @override
  String calendarRemovePathConfirm(Object name) {
    return 'Diese Aufgabe aus \"$name\" entfernen?';
  }

  @override
  String get calendarSandboxHint =>
      'Plane Aufgaben hier, bevor du sie einem Pfad zuweist.';

  @override
  String get chatAlertHide => 'Ausblenden';

  @override
  String get chatAlertIgnore => 'Ignorieren';

  @override
  String get chatAttachmentTapToLoad => 'Zum Laden tippen';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return '$recipient hinzugefügt';
  }

  @override
  String get chatMessageAddRecipients => 'Empfänger hinzufügen';

  @override
  String get chatMessageCreateChat => 'Chat erstellen';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return 'Chat konnte nicht erstellt werden: $reason';
  }

  @override
  String get chatMessageInfoDevice => 'Gerät';

  @override
  String get chatMessageInfoError => 'Fehler';

  @override
  String get chatMessageInfoProtocol => 'Protokoll';

  @override
  String get chatMessageInfoTimestamp => 'Zeitstempel';

  @override
  String get chatMessageOpenChat => 'Chat öffnen';

  @override
  String get chatMessageStatusDisplayed => 'Gelesen';

  @override
  String get chatMessageStatusReceived => 'Empfangen';

  @override
  String get chatMessageStatusSent => 'Gesendet';

  @override
  String get commonActions => 'Aktionen';

  @override
  String get commonNext => 'Weiter';

  @override
  String get commonPrevious => 'Zurück';

  @override
  String emailDemoAccountLabel(Object account) {
    return 'Konto: $account';
  }

  @override
  String get emailDemoDefaultMessage => 'Hallo von Axichat';

  @override
  String get emailDemoDisplayNameSelf => 'Ich';

  @override
  String get emailDemoErrorMissingPassphrase => 'Datenbank-Passphrase fehlt.';

  @override
  String get emailDemoErrorMissingPrefix => 'Datenbank-Präfix fehlt.';

  @override
  String get emailDemoErrorMissingProfile =>
      'Kein primäres Profil gefunden. Bitte zuerst anmelden.';

  @override
  String get emailDemoMessageLabel => 'Demo-Nachricht';

  @override
  String get emailDemoProvisionButton => 'E-Mail einrichten';

  @override
  String get emailDemoSendButton => 'Demo-Nachricht senden';

  @override
  String get emailDemoStatusIdle => 'Leerlauf';

  @override
  String emailDemoStatusLabel(Object status) {
    return 'Status: $status';
  }

  @override
  String get emailDemoStatusLoginToProvision =>
      'Melde dich an, um E-Mail einzurichten.';

  @override
  String get emailDemoStatusNotProvisioned => 'Nicht eingerichtet';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return 'Einrichtung fehlgeschlagen: $error';
  }

  @override
  String get emailDemoStatusProvisionFirst => 'Richte zuerst ein Konto ein.';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return 'Eingerichtet: $address';
  }

  @override
  String get emailDemoStatusProvisioning => 'E-Mail-Konto wird eingerichtet…';

  @override
  String get emailDemoStatusReady => 'Bereit';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return 'Senden fehlgeschlagen: $error';
  }

  @override
  String get emailDemoStatusSending => 'Demo-Nachricht wird gesendet…';

  @override
  String emailDemoStatusSent(Object id) {
    return 'Demo-Nachricht gesendet (id=$id)';
  }

  @override
  String get emailDemoTitle => 'E-Mail-Transport-Demo';

  @override
  String get verificationAddLabelPlaceholder => 'Label hinzufügen';

  @override
  String get verificationFingerprintChanged =>
      'Der Schlüssel dieses Geräts hat sich geändert. Prüfe vor der Verifizierung den neuen Fingerabdruck.';

  @override
  String get verificationFailed =>
      'Die Verschlüsselung konnte nicht aktualisiert werden. Bitte versuche es erneut.';

  @override
  String get verificationCurrentDevice => 'Aktuelles Gerät';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'Geräte-ID: $id';
  }

  @override
  String get verificationNotTrusted => 'Nicht vertrauenswürdig';

  @override
  String get verificationRegenerateDevice => 'Gerät neu erzeugen';

  @override
  String get verificationRegenerateWarning =>
      'Nur ausführen, wenn du dich gut auskennst.';

  @override
  String get verificationTrustBlind => 'Blindes Vertrauen';

  @override
  String get verificationTrustNone => 'Kein Vertrauen';

  @override
  String get verificationTrustVerified => 'Verifiziert';

  @override
  String get verificationTrusted => 'Vertrauenswürdig';

  @override
  String get avatarSavedMessage => 'Avatar gespeichert.';

  @override
  String get avatarOpenError => 'Datei konnte nicht geöffnet werden.';

  @override
  String get avatarReadError => 'Datei konnte nicht gelesen werden.';

  @override
  String get avatarInvalidImageError => 'Diese Datei ist kein gültiges Bild.';

  @override
  String get avatarProcessError => 'Bild konnte nicht verarbeitet werden.';

  @override
  String get avatarTemplateLoadError =>
      'Avatar-Option konnte nicht geladen werden.';

  @override
  String get avatarMissingDraftError =>
      'Wähle zuerst einen Avatar aus oder erstelle ihn.';

  @override
  String get avatarXmppDisconnectedError =>
      'Verbinde dich mit XMPP, bevor du deinen Avatar speicherst.';

  @override
  String get avatarPublishRejectedError =>
      'Dein Server hat die Avatar-Veröffentlichung abgelehnt.';

  @override
  String get avatarPublishTimeoutError =>
      'Avatar-Upload hat zu lange gedauert. Bitte versuche es erneut.';

  @override
  String get avatarPublishGenericError =>
      'Avatar konnte nicht veröffentlicht werden. Prüfe die Verbindung und versuche es erneut.';

  @override
  String get avatarPublishUnexpectedError =>
      'Unerwarteter Fehler beim Hochladen des Avatars.';

  @override
  String get avatarCropTitle => 'Zuschneiden & Fokus';

  @override
  String get avatarCropDescription =>
      'Ziehe oder ändere die Größe des Quadrats, um den Zuschnitt festzulegen. Setze ihn auf die Mitte zurück und orientiere dich am Kreis, damit er zum gespeicherten Avatar passt.';

  @override
  String get avatarCropPlaceholder =>
      'Füge ein Foto hinzu oder wähle einen Standard-Avatar, um den Ausschnitt anzupassen.';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return 'Zuschnitt: $pixels px';
  }

  @override
  String get avatarCropSavedSize => 'Gespeichert mit 256×256 • < 64 KB';

  @override
  String get avatarBackgroundTitle => 'Hintergrundfarbe';

  @override
  String get avatarBackgroundDescription =>
      'Verwende das Farbrad oder Vorgaben, um transparente Avatare vor dem Speichern einzufärben.';

  @override
  String get avatarBackgroundWheelTitle => 'Farbrad & Hex';

  @override
  String get avatarBackgroundWheelDescription =>
      'Ziehe am Farbrad oder gib einen Hex-Wert ein.';

  @override
  String get avatarBackgroundTransparent => 'Durchsichtig';

  @override
  String get avatarBackgroundPreview =>
      'Vorschau der gespeicherten Kreisfärbung.';

  @override
  String get avatarDefaultsTitle => 'Standard-Avatare';

  @override
  String get avatarCategoryAbstract => 'Abstrakt';

  @override
  String get avatarCategoryStem => 'MINT';

  @override
  String get avatarCategorySports => 'Sport';

  @override
  String get avatarCategoryMusic => 'Musik';

  @override
  String get avatarCategoryMisc => 'Hobbys & Spiele';

  @override
  String avatarTemplateAbstract(Object index) {
    return 'Abstrakt $index';
  }

  @override
  String get avatarTemplateAtom => 'Atom';

  @override
  String get avatarTemplateBeaker => 'Becherglas';

  @override
  String get avatarTemplateCompass => 'Kompass';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => 'Zahnrad';

  @override
  String get avatarTemplateGlobe => 'Globus';

  @override
  String get avatarTemplateLaptop => 'Notebook';

  @override
  String get avatarTemplateMicroscope => 'Mikroskop';

  @override
  String get avatarTemplateRobot => 'Roboter';

  @override
  String get avatarTemplateStethoscope => 'Stethoskop';

  @override
  String get avatarTemplateTelescope => 'Teleskop';

  @override
  String get avatarTemplateArchery => 'Bogenschießen';

  @override
  String get avatarTemplateBaseball => 'Baseball';

  @override
  String get avatarTemplateBasketball => 'Basketball';

  @override
  String get avatarTemplateBoxing => 'Boxen';

  @override
  String get avatarTemplateCycling => 'Radsport';

  @override
  String get avatarTemplateDarts => 'Dart';

  @override
  String get avatarTemplateFootball => 'Football';

  @override
  String get avatarTemplateGolf => 'Golf';

  @override
  String get avatarTemplatePingPong => 'Tischtennis';

  @override
  String get avatarTemplateSkiing => 'Skifahren';

  @override
  String get avatarTemplateSoccer => 'Fußball';

  @override
  String get avatarTemplateTennis => 'Tennis';

  @override
  String get avatarTemplateVolleyball => 'Volleyball';

  @override
  String get avatarTemplateDrums => 'Schlagzeug';

  @override
  String get avatarTemplateElectricGuitar => 'E-Gitarre';

  @override
  String get avatarTemplateGuitar => 'Gitarre';

  @override
  String get avatarTemplateMicrophone => 'Mikrofon';

  @override
  String get avatarTemplatePiano => 'Klavier';

  @override
  String get avatarTemplateSaxophone => 'Saxofon';

  @override
  String get avatarTemplateViolin => 'Violine';

  @override
  String get avatarTemplateCards => 'Karten';

  @override
  String get avatarTemplateChess => 'Schach';

  @override
  String get avatarTemplateChessAlt => 'Schach Alt';

  @override
  String get avatarTemplateDice => 'Würfel';

  @override
  String get avatarTemplateDiceAlt => 'Würfel Alt';

  @override
  String get avatarTemplateEsports => 'E-Sport';

  @override
  String get avatarTemplateSword => 'Schwert';

  @override
  String get avatarTemplateVideoGames => 'Videospiele';

  @override
  String get avatarTemplateVideoGamesAlt => 'Videospiele Alt';

  @override
  String get commonDone => 'Fertig';

  @override
  String get commonRename => 'Umbenennen';

  @override
  String get calendarHour => 'Stunde';

  @override
  String get calendarMinute => 'Minute';

  @override
  String get calendarPasteTaskHere => 'Aufgabe hier einfügen';

  @override
  String get calendarQuickAddTask => 'Schnell Aufgabe hinzufügen';

  @override
  String get calendarSplitTaskAt => 'Aufgabe teilen bei';

  @override
  String get calendarAddDayEvent => 'Tagesereignis hinzufügen';

  @override
  String get calendarZoomOut => 'Verkleinern (Strg/Cmd + -)';

  @override
  String get calendarZoomIn => 'Vergrößern (Strg/Cmd + +)';

  @override
  String get calendarChecklistItem => 'Checklistenpunkt';

  @override
  String get calendarRemoveItem => 'Eintrag entfernen';

  @override
  String get calendarChecklistAddHint => 'Eintrag hinzufügen';

  @override
  String get calendarAddChecklistItem => 'Checklistenpunkt hinzufügen';

  @override
  String get calendarRepeatTimes => 'Wiederholungen';

  @override
  String get calendarDayEventHint => 'Geburtstag, Feiertag oder Notiz';

  @override
  String get calendarOptionalDetails => 'Optionale Details';

  @override
  String get calendarDates => 'Termine';

  @override
  String get calendarTaskEntryHint => 'Was ist zu tun?';

  @override
  String get calendarDescriptionLabel => 'Beschreibung';

  @override
  String get calendarLocationLabel => 'Ort';

  @override
  String get calendarSetDeadline => 'Frist festlegen';

  @override
  String get calendarTaskTitleHint => 'Aufgabentitel';

  @override
  String get calendarDescriptionOptionalHint => 'Beschreibung (optional)';

  @override
  String get calendarLocationOptionalHint => 'Ort (optional)';

  @override
  String get calendarCloseTooltip => 'Schließen';

  @override
  String get calendarBranch => 'Zweig';

  @override
  String get calendarPickDifferentTask =>
      'Andere Aufgabe für diesen Slot wählen';

  @override
  String get calendarSyncRequest => 'Abrufen';

  @override
  String get calendarSyncPush => 'Senden';

  @override
  String get calendarImportant => 'Wichtig';

  @override
  String get calendarUrgent => 'Dringend';

  @override
  String get calendarClearSchedule => 'Zeitplan löschen';

  @override
  String get calendarEditTaskTooltip => 'Aufgabe bearbeiten';

  @override
  String get calendarDeleteTaskTooltip => 'Aufgabe löschen';

  @override
  String get calendarBackToChats => 'Zurück zu Chats';

  @override
  String get calendarBackToLogin => 'Zurück zur Anmeldung';

  @override
  String get calendarRemindersSection => 'Erinnerungen';

  @override
  String get settingsAutoLoadEmailImages => 'E-Mail-Bilder automatisch laden';

  @override
  String get settingsAutoLoadEmailImagesDescription =>
      'Kann Ihre IP-Adresse an Absender preisgeben';

  @override
  String get settingsAutoDownloadImages => 'Bilder automatisch herunterladen';

  @override
  String get settingsAutoDownloadImagesDescription =>
      'Gilt, wenn dieser Chat automatische Downloads erlaubt.';

  @override
  String get settingsAutoDownloadVideos => 'Videos automatisch herunterladen';

  @override
  String get settingsAutoDownloadVideosDescription =>
      'Gilt, wenn dieser Chat automatische Downloads erlaubt.';

  @override
  String get settingsAutoDownloadDocuments =>
      'Dokumente automatisch herunterladen';

  @override
  String get settingsAutoDownloadDocumentsDescription =>
      'Gilt, wenn dieser Chat automatische Downloads erlaubt.';

  @override
  String get settingsAutoDownloadArchives =>
      'Archive automatisch herunterladen';

  @override
  String get settingsAutoDownloadArchivesDescription =>
      'Gilt, wenn dieser Chat automatische Downloads erlaubt.';

  @override
  String get settingsAutoDownloadScopeAlways => 'Immer';

  @override
  String get settingsAutoDownloadScopeTrustedContacts =>
      'Nur für vertrauenswürdige Kontakte.';

  @override
  String get emailEncryptionBetaLabel => 'E-Mail-Verschlüsselung';

  @override
  String get emailEncryptionBetaChip => 'Experimentell';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return 'Aktiviert für $address';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return 'Deaktiviert für $address';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return 'Deaktiviert für $address; vorhandener Schlüssel auf diesem Gerät';
  }

  @override
  String get emailEncryptionBetaEnableAction => 'Einschalten';

  @override
  String get emailEncryptionBetaDisableAction => 'Ausschalten';

  @override
  String get emailEncryptionBetaWarningTitle => 'E-Mail-Verschlüsselung';

  @override
  String get emailEncryptionBetaWarningBody =>
      'Aktiviere dies nur, wenn du OpenPGP-Schlüssel verstehst. Dies ist eine einmalige Schlüsseleinrichtung: Wenn dieses Gerät noch keinen E-Mail-Verschlüsselungsschlüssel hat, wird der Schlüssel, den du als Nächstes importierst oder erstellst, zum lokalen eigenen Schlüssel für dieses E-Mail-Konto. Betrachte dies als deine einzige Chance, deinen eigenen privaten Schlüssel für dieses Konto zu importieren; sobald ein eigener Schlüssel existiert, verwendet Axichat diesen Schlüssel und bietet hier keinen Ersatz an. Diese Beta kann E-Mail weniger bequem machen: Die Verschlüsselung ist opportunistisch, nicht jede ausgehende E-Mail wird verschlüsselt, und verschlüsselte E-Mails sind geräteübergreifend schwieriger zu verwenden. Jedes Gerät muss denselben privaten Schlüssel manuell importieren, sonst kann es verschlüsselte Nachrichten möglicherweise nicht lesen. Diese Einstellung betrifft nur E-Mail-Versand. Normale Chat-/XMPP-Sendungen verwenden diese OpenPGP-E-Mail-Verschlüsselung nicht, es sei denn, du sendest über das Menü nach langem Drücken der Senden-Schaltfläche als E-Mail oder aktivierst E-Mail-Senden in den Einstellungen dieses Chats. Wenn du die normale E-Mail-Erfahrung möchtest, lasse dies ausgeschaltet.';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      'Dieses Gerät hat bereits einen OpenPGP-E-Mail-Schlüssel für dieses Konto. Beim Aktivieren wird dieser vorhandene Schlüssel verwendet; Axichat bietet hier keinen Import oder Ersatz an. Du kannst die Beta später für zukünftige Sendungen deaktivieren, aber dadurch wird der Schlüssel nicht gelöscht oder geändert. Diese Einstellung betrifft nur E-Mail-Versand. Normale Chat-/XMPP-Sendungen verwenden diese OpenPGP-E-Mail-Verschlüsselung nicht, es sei denn, du sendest über das Menü nach langem Drücken der Senden-Schaltfläche als E-Mail oder aktivierst E-Mail-Senden in den Einstellungen dieses Chats.';

  @override
  String get emailEncryptionBetaChooseActionTitle =>
      'Schlüsseleinrichtung wählen';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      'Dies ist deine einzige Chance, deinen eigenen privaten Schlüssel für dieses Konto zu importieren. Importiere jetzt einen unverschlüsselten ASCII-armored privaten OpenPGP-Schlüssel oder erstelle einen neuen Schlüssel und speichere das exportierte Archiv.';

  @override
  String get emailEncryptionBetaImportAction => 'Schlüssel importieren';

  @override
  String get emailEncryptionBetaCreateAction => 'Schlüssel erstellen';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      'Verwende einen unverschlüsselten ASCII-armored privaten OpenPGP-Schlüssel. Passphrase-geschützte und binäre .gpg-Schlüssel werden in dieser Beta nicht unterstützt.';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      'Dieses Archiv enthält mehrere mögliche private Schlüssel. Exportarchive benötigen genau einen standardmäßigen privaten Schlüssel.';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      'Kein ASCII-armored privater OpenPGP-Schlüssel gefunden.';

  @override
  String get emailEncryptionBetaImportFailed =>
      'Schlüsselimport fehlgeschlagen. Passphrase-geschützte Schlüssel werden in dieser Beta nicht unterstützt.';

  @override
  String get emailEncryptionBetaExportFailed =>
      'Schlüsselexport fehlgeschlagen.';

  @override
  String get emailEncryptionBetaSaveFailed =>
      'Das Schlüsselarchiv wurde nicht gespeichert.';

  @override
  String get emailEncryptionBetaNoActiveAccount =>
      'Richte E-Mail ein, bevor du die E-Mail-Verschlüsselungs-Beta aktivierst.';

  @override
  String get emailEncryptionBetaActivationSuccess =>
      'Die E-Mail-Verschlüsselungs-Beta ist auf diesem Gerät aktiviert.';

  @override
  String get emailEncryptionBetaDisableSuccess =>
      'Die E-Mail-Verschlüsselungs-Beta ist für zukünftige neue Sendungen deaktiviert.';

  @override
  String get emailEncryptionKeyIdentityWarningTitle =>
      'Schlüsselidentität bestätigen';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return 'Dieser private Schlüssel enthält nicht die aktive E-Mail-Adresse. Fingerabdruck: $fingerprint. Identitäten: $identities. Fahre nur fort, wenn du überprüft hast, dass dieser Schlüssel zum aktiven Konto gehört.';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities =>
      'Keine Identitäten im Schlüssel';

  @override
  String get contactEmailEncryptionTitle => 'E-Mail-Verschlüsselungsschlüssel';

  @override
  String get contactEmailEncryptionActive => 'Aktiv';

  @override
  String get contactEmailEncryptionInactiveBetaOff => 'Gespeichert';

  @override
  String get contactEmailEncryptionNoKey =>
      'Füge einen öffentlichen Kontaktschlüssel hinzu, um zukünftige neue E-Mails zu verschlüsseln, wenn deine E-Mail-Verschlüsselungs-Beta aktiviert ist.';

  @override
  String get contactEmailEncryptionNoActiveAccount =>
      'Richte E-Mail ein, bevor du öffentliche Kontaktschlüssel hinzufügst.';

  @override
  String get contactEmailEncryptionAddPublicKey =>
      'Öffentlichen Schlüssel hinzufügen';

  @override
  String get contactEmailEncryptionReplacePublicKey =>
      'Öffentlichen Schlüssel ersetzen';

  @override
  String get contactEmailEncryptionRemovePublicKey => 'Schlüssel entfernen';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return 'Den gespeicherten öffentlichen Schlüssel für $address entfernen? Zukünftige neue E-Mails verwenden normales Autocrypt-Verhalten.';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return 'Fingerabdruck: $fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle =>
      'Kontaktschlüssel bestätigen';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return 'Dieser öffentliche Schlüssel enthält $address nicht. Fingerabdruck: $fingerprint. Identitäten: $identities. Fahre nur fort, wenn du überprüft hast, dass dieser Schlüssel zu diesem Kontakt gehört.';
  }

  @override
  String get contactEmailEncryptionImportSuccess =>
      'Öffentlicher Kontaktschlüssel gespeichert.';

  @override
  String get contactEmailEncryptionRemoveSuccess =>
      'Öffentlicher Kontaktschlüssel entfernt.';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      'Verwende genau eine unverschlüsselte ASCII-armored OpenPGP-Datei mit öffentlichem Schlüssel.';

  @override
  String get contactEmailEncryptionImportFailed =>
      'Import des öffentlichen Kontaktschlüssels fehlgeschlagen.';

  @override
  String get contactEmailEncryptionRemoveFailed =>
      'Entfernen des öffentlichen Kontaktschlüssels fehlgeschlagen.';

  @override
  String get emailContactsImportTitle => 'Kontakte importieren';

  @override
  String get historyCorrectAccountAddress =>
      'Korrigiere die Adresse und melde dich erneut an. Bestehende Unterhaltungen bleiben beim ursprünglichen Konto.';

  @override
  String get historyEmailWindow =>
      'Der Posteingang wird abschnittsweise geprüft. Gesendete E-Mails werden für denselben Zeitraum geprüft.';

  @override
  String get historyImportPaused => 'Import pausiert.';

  @override
  String get historyChooseSentFolder =>
      'Wähle den Ordner, in dem dieses Konto gesendete E-Mails speichert. Axichat durchsucht dafür einen Ordner. Du kannst ihn später wechseln.';

  @override
  String get historyIndexingSent => 'Datumsangaben in Gesendet werden geprüft';

  @override
  String get historyImportingSent => 'Gesendete E-Mails werden importiert';

  @override
  String get historyWindowComplete => 'Zeitraum vollständig geprüft';

  @override
  String historyInboxCount(int n, int limit) {
    return 'Posteingang: $n von bis zu $limit geprüft';
  }

  @override
  String historySentCount(int n, int total) {
    return 'Gesendet: $n von $total geprüft';
  }

  @override
  String historySentSince(String date) {
    return 'Gesendet seit $date';
  }

  @override
  String historyAddedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Nachrichten importiert',
      one: '1 Nachricht importiert',
    );
    return '$_temp0';
  }

  @override
  String historyUnplacedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n E-Mails übersprungen',
      one: '1 E-Mail übersprungen',
    );
    return '$_temp0';
  }

  @override
  String get historyImportTitle => 'Nachrichtenverlauf importieren';

  @override
  String get historyImportDescription =>
      'Wähle ein Konto und die Anzahl älterer Einträge. Die neuesten verfügbaren Einträge kommen zuerst.';

  @override
  String get historyImportLimit => 'Nachrichten pro Import';

  @override
  String get historyImportUnavailable => 'Konto nicht verfügbar';

  @override
  String get historyImportQueued => 'Warten auf den Start';

  @override
  String get historyImportChecking => 'Server wird geprüft';

  @override
  String get historyImportSaving =>
      'Nachrichten werden auf diesem Gerät gespeichert';

  @override
  String get historyImportMore => 'Weiterer Verlauf verfügbar';

  @override
  String get historyImportEmpty => 'Keine älteren Einträge gefunden';

  @override
  String get historyImportExhausted => 'Anfang des Archivs erreicht';

  @override
  String get historyImportFailed =>
      'Import unterbrochen. Du kannst ab der letzten gespeicherten Seite fortfahren.';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return '$checked von bis zu $limit geprüft · $added hinzugefügt';
  }

  @override
  String get emailHistoryImportTitle => 'E-Mail-Verlauf importieren';

  @override
  String get emailHistoryImportBannerBody =>
      'Wenn dieses Postfach bereits E-Mails enthält, importiere sie auf dieses Gerät. Lass die App geöffnet, bis der Import abgeschlossen ist. Große Postfächer können eine Weile dauern.';

  @override
  String get emailHistoryImportBannerAction => 'Importieren';

  @override
  String get emailHistoryImportBannerRetry => 'Erneut versuchen';

  @override
  String get emailHistoryImportBannerDismiss => 'Nicht jetzt';

  @override
  String get emailHistoryImportCompletedTitle =>
      'Prüfung des E-Mail-Verlaufs abgeschlossen';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat hat nach älteren E-Mails gesucht und die verfügbaren Nachrichten hinzugefügt. Wenn noch E-Mails fehlen, kannst du es unter $location erneut versuchen.';
  }

  @override
  String get emailHistoryImportFailedTitle =>
      'E-Mail-Import nicht abgeschlossen';

  @override
  String get emailHistoryImportFailedBody =>
      'Der Import konnte nicht abgeschlossen werden. Prüfe deine Verbindung, lass die App geöffnet und versuche es erneut.';

  @override
  String get emailHistoryImportStartedMessage =>
      'Import des E-Mail-Verlaufs gestartet.';

  @override
  String get emailHistoryImportFailedMessage =>
      'Import des E-Mail-Verlaufs konnte nicht gestartet werden.';

  @override
  String get emailContactsImportSubtitle =>
      'Gmail-, Outlook-, Yahoo-CSVs oder vCards.';

  @override
  String get emailContactsImportFileAccessError =>
      'Auf die ausgewählte Datei kann nicht zugegriffen werden.';

  @override
  String get emailContactsImportAction => 'Importieren';

  @override
  String get emailContactsImportFormatLabel => 'Dateiformat';

  @override
  String get emailContactsImportFileLabel => 'Datei';

  @override
  String get emailContactsImportNoFile => 'Keine Datei ausgewählt';

  @override
  String get emailContactsImportChooseFile => 'Datei auswählen';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => 'Allgemeines CSV';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts =>
      'Keine gültigen Kontakte gefunden.';

  @override
  String get emailContactsImportAccountRequired =>
      'Richte E-Mail ein, bevor du Kontakte importierst.';

  @override
  String get emailContactsImportEmptyFile => 'Die ausgewählte Datei ist leer.';

  @override
  String get emailContactsImportReadFailure =>
      'Diese Datei konnte nicht gelesen werden.';

  @override
  String get emailContactsImportFileTooLarge =>
      'Diese Datei ist zu groß zum Importieren.';

  @override
  String get emailContactsImportUnsupportedFile =>
      'Nicht unterstützter Dateityp.';

  @override
  String get emailContactsImportNoContacts =>
      'In dieser Datei wurden keine Kontakte gefunden.';

  @override
  String get emailContactsImportTooManyContacts =>
      'Diese Datei enthält zu viele Kontakte zum Importieren.';

  @override
  String get emailContactsImportFailed => 'Import fehlgeschlagen.';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return 'Importiert: $imported Kontakte. $duplicates Duplikate, $invalid ungültig, $failed fehlgeschlagen.';
  }

  @override
  String get fanOutErrorNoRecipients => 'Wähle mindestens einen Empfänger aus.';

  @override
  String get fanOutErrorResolveFailed =>
      'Empfänger konnten nicht aufgelöst werden.';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return 'Zu viele Empfänger (max. $max).';
  }

  @override
  String get fanOutErrorEmptyMessage =>
      'Füge vor dem Senden eine Nachricht oder einen Anhang hinzu.';

  @override
  String get emailForwardingGuideTitle => 'Bestehende E-Mails weiterleiten';

  @override
  String get emailForwardingGuideSubtitle =>
      'Leite E-Mails von Gmail, Outlook oder einem anderen Anbieter weiter.';

  @override
  String get emailForwardingWelcomeTitle => 'Willkommen bei Axichat';

  @override
  String get emailForwardingGuideIntro =>
      'Empfange weitergeleitete Nachrichten an deiner Axichat-Adresse. Die Weiterleitung synchronisiert das ursprüngliche Postfach nicht und sendet nicht unter dessen Adresse.';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle =>
      'E-Mail-Weiterleitung einrichten';

  @override
  String get emailForwardingGuideAddressHint =>
      'Gib diese Adresse in den Weiterleitungs-Einstellungen deines Anbieters ein.';

  @override
  String get emailForwardingGuideAddressFallback =>
      'Deine Axichat-Adresse wird hier angezeigt.';

  @override
  String get emailForwardingGuideLinksTitle =>
      'Das muss in deinem bestehenden E-Mail-Client erledigt werden. Dein Anbieter sollte Anleitungen haben. Wenn du Gmail oder Outlook nutzt, findest du hier deren Anleitungen:';

  @override
  String get emailForwardingGuideLinksSubtitle =>
      'Suche in der Hilfe deines Anbieters oder starte hier:';

  @override
  String get emailForwardingWelcomeSetupFrom => 'Weiterleitung einrichten von:';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      'Wenn du einen anderen Anbieter verwendest, sollte dessen Website ebenfalls Anleitungen enthalten.';

  @override
  String get emailForwardingGuideNotificationsTitle =>
      'Nachrichtenbenachrichtigungen';

  @override
  String get emailForwardingGuideSettingsHint =>
      'Das kann später in den Einstellungen erledigt werden.';

  @override
  String get emailForwardingGuideSkipLabel => 'Jetzt überspringen';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => 'Text zum Hinzufügen auswählen';

  @override
  String get notificationChannelMessages => 'Nachrichten';

  @override
  String get notificationNewMessageTitle => 'Neue Nachricht';

  @override
  String get notificationNewEmailTitle => 'Neue E-Mail';

  @override
  String get notificationOpenAction => 'Benachrichtigung öffnen';

  @override
  String get notificationAttachmentLabel => 'Anhang';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return 'Anhang: $filename';
  }

  @override
  String get notificationReactionFallback => 'Neue Reaktion';

  @override
  String notificationReactionLabel(String reaction) {
    return 'Reaktion: $reaction';
  }

  @override
  String get notificationWebxdcFallback => 'Neues Update';

  @override
  String get notificationBackgroundConnectionDisabledTitle =>
      'Hintergrundverbindung deaktiviert';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android hat den Nachrichtendienst von Axichat blockiert. Aktiviere Overlay- und Akku-Optimierungsberechtigungen erneut, um Hintergrundnachrichten wiederherzustellen.';

  @override
  String get calendarReminderDeadlineNow => 'Frist jetzt';

  @override
  String calendarReminderDueIn(Object duration) {
    return 'Fällig in $duration';
  }

  @override
  String get calendarReminderStartingNow => 'Startet jetzt';

  @override
  String calendarReminderStartsIn(Object duration) {
    return 'Startet in $duration';
  }

  @override
  String get calendarReminderHappeningToday => 'Findet heute statt';

  @override
  String calendarReminderIn(Object duration) {
    return 'Innerhalb von $duration';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '$count Tag',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stunden',
      one: '$count Stunde',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Minuten',
      one: '$count Minute',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => 'Kalender exportieren';

  @override
  String get calendarBackupCalendar => 'Kalender sichern';

  @override
  String get calendarImportCalendar => 'Kalender importieren';

  @override
  String get calendarSyncStatusSyncing => 'Synchronisiere...';

  @override
  String get calendarSyncStatusFailed => 'Synchronisierung fehlgeschlagen';

  @override
  String get calendarSyncStatusSynced => 'Synchronisiert';

  @override
  String get calendarSyncStatusIdle => 'Noch nicht synchronisiert';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return 'Aufgabe teilen um $time';
  }

  @override
  String get calendarSplitSelectTime => 'Teilzeit auswählen';

  @override
  String get calendarTaskMarkIncomplete => 'Als unvollständig markieren';

  @override
  String get calendarTaskCompleteAction => 'Abschließen';

  @override
  String get calendarTaskMarkComplete => 'Als abgeschlossen markieren';

  @override
  String get calendarTaskRemoveImportant => 'Wichtig-Markierung entfernen';

  @override
  String get calendarTaskMarkImportant => 'Als wichtig markieren';

  @override
  String get calendarTaskRemoveUrgent => 'Dringend-Markierung entfernen';

  @override
  String get calendarTaskMarkUrgent => 'Als dringend markieren';

  @override
  String get calendarDeselectTask => 'Aufgabe abwählen';

  @override
  String get calendarAddTaskToSelection => 'Aufgabe zur Auswahl hinzufügen';

  @override
  String get calendarSelectTask => 'Aufgabe auswählen';

  @override
  String get calendarDeselectAllRepeats => 'Alle Wiederholungen abwählen';

  @override
  String get calendarAddAllRepeats => 'Alle Wiederholungen hinzufügen';

  @override
  String get calendarSelectAllRepeats => 'Alle Wiederholungen auswählen';

  @override
  String get calendarAddToSelection => 'Zur Auswahl hinzufügen';

  @override
  String get calendarSelectAllTasks => 'Alle Aufgaben auswählen';

  @override
  String get calendarExitSelectionMode => 'Auswahlmodus beenden';

  @override
  String get calendarSplitTask => 'Aufgabe teilen';

  @override
  String get calendarCopyTemplate => 'Vorlage kopieren';

  @override
  String calendarTaskAddedMessage(Object title) {
    return 'Aufgabe \"$title\" hinzugefügt';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Aufgaben hinzugefügt',
      one: '# Aufgabe hinzugefügt',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return 'Aufgabe \"$title\" entfernt';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Aufgaben entfernt',
      one: '# Aufgabe entfernt',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => 'Aufgabe entfernt';

  @override
  String get calendarDeadlinePlaceholder => 'Frist festlegen (optional)';

  @override
  String get calendarTaskDescriptionHint => 'Beschreibung (optional)';

  @override
  String get calendarTaskLocationHint => 'Ort (optional)';

  @override
  String get calendarPickDateLabel => 'Datum auswählen';

  @override
  String get calendarPickTimeLabel => 'Uhrzeit auswählen';

  @override
  String get calendarReminderLabel => 'Erinnerung';

  @override
  String get calendarEditDayEventTitle => 'Tagesereignis bearbeiten';

  @override
  String get calendarNewDayEventTitle => 'Neues Tagesereignis';

  @override
  String get commonAdd => 'Hinzufügen';

  @override
  String get commonTitle => 'Titel';

  @override
  String get calendarShareUnavailable =>
      'Kalenderfreigabe ist nicht verfügbar.';

  @override
  String get calendarShareAvailability => 'Verfügbarkeit teilen';

  @override
  String get calendarShortcutUndo => 'Strg/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Strg/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip ($shortcut)';
  }

  @override
  String get calendarDragCanceled => 'Ziehen abgebrochen';

  @override
  String get calendarDensity => 'Kalenderdichte';

  @override
  String get calendarZoomLabelCompact => 'Kompakt';

  @override
  String get calendarZoomLabelComfort => 'Komfort';

  @override
  String get calendarZoomLabelExpanded => 'Erweitert';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '${minutes}m';
  }

  @override
  String get calendarGuestModeNotice =>
      'Gastmodus – Aufgaben werden nur lokal auf diesem Gerät gespeichert';

  @override
  String get calendarGuestTryAction => 'Gastkalender ausprobieren';

  @override
  String get calendarGuestSignUpToSync => 'Zum Synchronisieren registrieren';

  @override
  String get calendarGuestExportNoData =>
      'Keine Kalenderdaten zum Export verfügbar.';

  @override
  String get calendarGuestExportTitle => 'Gastkalender exportieren';

  @override
  String get calendarGuestExportShareSubject => 'Axichat-Gastkalender-Export';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Axichat-Gastkalender-Export ($format)';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return 'Kalenderexport fehlgeschlagen: $error';
  }

  @override
  String get calendarGuestImportTitle => 'Kalender importieren';

  @override
  String get calendarGuestImportWarningMessage =>
      'Der Import führt Daten zusammen und überschreibt passende Einträge in deinem aktuellen Kalender. Fortfahren?';

  @override
  String get calendarGuestImportConfirmLabel => 'Importieren';

  @override
  String get calendarGuestImportFileAccessError =>
      'Ausgewählte Datei kann nicht geöffnet werden.';

  @override
  String get calendarGuestImportNoData =>
      'Keine Kalenderdaten in der ausgewählten Datei gefunden.';

  @override
  String get calendarGuestImportFailed =>
      'Import konnte Änderungen nicht anwenden.';

  @override
  String get calendarGuestImportSuccess => 'Kalenderdaten importiert.';

  @override
  String get calendarGuestImportNoTasks =>
      'Keine Aufgaben in der ausgewählten Datei gefunden.';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# Aufgaben',
      one: '# Aufgabe',
    );
    return 'Importiert: $_temp0.';
  }

  @override
  String calendarGuestImportError(Object error) {
    return 'Import fehlgeschlagen: $error';
  }

  @override
  String get blocklistEmpty => 'Niemand blockiert';

  @override
  String get chatMessageSubjectLabel => 'Betreff';

  @override
  String get chatMessageRecipientsLabel => 'Empfänger';

  @override
  String get chatMessageAlsoSentToLabel => 'Außerdem gesendet an';

  @override
  String chatMessageFromLabel(Object sender) {
    return 'Von $sender';
  }

  @override
  String get chatMessageReactionsLabel => 'Reaktionen';

  @override
  String get commonClearSelection => 'Auswahl löschen';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ausgewählt',
      one: '$count ausgewählt',
    );
    return '$_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'OMEMO-Geräte-Fingerabdruck';

  @override
  String get profileFingerprintUnavailable => 'Fingerabdruck nicht verfügbar';

  @override
  String get axiVersionCurrentFeatures => 'Aktuelle Funktionen:';

  @override
  String get axiVersionCurrentFeaturesList => 'Nachrichten, Präsenz';

  @override
  String get axiVersionComingNext => 'Als Nächstes:';

  @override
  String get axiVersionComingNextList => 'Gruppenchat, Multimedia';

  @override
  String get commonMoreOptions => 'Weitere Optionen';

  @override
  String get commonAreYouSure => 'Bist du sicher?';

  @override
  String get commonAll => 'Alle';

  @override
  String get languageSystem => 'Systemstandard';

  @override
  String get languageEnglish => 'Englisch';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageSpanish => 'Spanisch';

  @override
  String get languageFrench => 'Französisch';

  @override
  String get languageChineseSimplified => 'Chinesisch (vereinfacht)';

  @override
  String get languageChineseHongKong => 'Chinesisch (Hongkong)';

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
  String get transferStageSelecting => 'Ziel auswählen';

  @override
  String get transferStageReading => 'Lesen';

  @override
  String get transferStageDecoding => 'Dekodieren';

  @override
  String get transferStagePreparing => 'Vorbereiten';

  @override
  String get transferStageEncoding => 'Kodieren';

  @override
  String get transferStageWriting => 'Schreiben';

  @override
  String get transferCancelled => 'Abgebrochen';

  @override
  String get transferSaved => 'Gespeichert';

  @override
  String get transferReplaceTitle => 'Vorhandene Datei ersetzen?';

  @override
  String transferReplaceMessage(String path) {
    return 'Der bisherige Inhalt dieser Datei geht beim Ersetzen dauerhaft verloren.\n$path';
  }

  @override
  String get transferReplace => 'Ersetzen';

  @override
  String get transferOpenFolder => 'Ordner öffnen';

  @override
  String get transferOpenFailed =>
      'Die gespeicherte Datei oder der Ordner konnte nicht geöffnet werden.';

  @override
  String transferOpenInFiles(String filename) {
    return 'Öffne die Datei in der Dateien-App.\n$filename';
  }

  @override
  String get transferFailed => 'Speichern nicht möglich';

  @override
  String get calendarImportFormatsDescription =>
      'ICS-Kalender importieren oder eine Axichat-JSON-Sicherung wiederherstellen.';

  @override
  String get calendarExportIcsDescription =>
      'In anderen Kalender-Apps verwenden.';

  @override
  String get calendarBackupJsonDescription =>
      'Vollständigere Axichat-Sicherung zur Wiederherstellung in dieser App.';

  @override
  String get calendarTransferNoDataExport =>
      'Keine Kalenderdaten zum Exportieren verfügbar.';

  @override
  String get calendarTransferExportSubject => 'Axichat-Kalenderexport';

  @override
  String calendarTransferExportText(String format) {
    return 'Axichat-Kalenderexport ($format)';
  }

  @override
  String get calendarTransferExportReady => 'Export gespeichert.';

  @override
  String calendarTransferExportFailed(String error) {
    return 'Kalenderexport fehlgeschlagen: $error';
  }

  @override
  String get calendarTransferImportWarning =>
      'Der Import fügt neue Einträge hinzu und übernimmt gespeicherte Änderungen für passende Einträge. Passende Einträge können aktualisiert oder entfernt werden.';

  @override
  String get calendarTransferImportConfirm => 'Importieren';

  @override
  String get calendarTransferFileAccessFailed =>
      'Zugriff auf die ausgewählte Datei nicht möglich.';

  @override
  String get calendarTransferNoDataImport =>
      'Keine Kalenderdaten in der ausgewählten Datei gefunden.';

  @override
  String get calendarTransferImportFailed =>
      'Import konnte nicht angewendet werden.';

  @override
  String get calendarTransferImportSuccess => 'Kalenderdaten importiert.';

  @override
  String get calendarTransferNoTasksDetected =>
      'Keine Aufgaben in der ausgewählten Datei gefunden.';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'n',
      one: '',
    );
    return 'Importiert $count Aufgabe$_temp0.';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return 'Import fehlgeschlagen: $error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => 'Verfügbarkeitsfenster';

  @override
  String get calendarAvailabilityWindowsSubtitle =>
      'Definiere die Zeitbereiche, die du teilen möchtest.';

  @override
  String get calendarAvailabilityWindowsLabel => 'Fenster';

  @override
  String get calendarAvailabilityNoWindows => 'Noch keine Fenster.';

  @override
  String get calendarAvailabilityWindowLabel => 'Fenster';

  @override
  String get calendarAvailabilitySummaryLabel => 'Zusammenfassung';

  @override
  String get calendarAvailabilitySummaryHint => 'Optionale Bezeichnung';

  @override
  String get calendarAvailabilityNotesLabel => 'Notizen';

  @override
  String get calendarAvailabilityNotesHint => 'Optionale Details';

  @override
  String get calendarAvailabilityAddWindow => 'Fenster hinzufügen';

  @override
  String get calendarAvailabilitySaveWindows => 'Fenster speichern';

  @override
  String get calendarAvailabilityEmptyWindowsError =>
      'Füge mindestens ein Verfügbarkeitsfenster hinzu.';

  @override
  String get calendarAvailabilityInvalidRangeError =>
      'Prüfe die Fensterbereiche vor dem Speichern.';

  @override
  String get calendarTaskShareTitle => 'Aufgabe teilen';

  @override
  String get calendarTaskShareSubtitle => 'Sende diese Aufgabe an einen Chat.';

  @override
  String get calendarTaskShareTarget => 'Teilen mit';

  @override
  String get calendarTaskShareMissingChats => 'Keine Chats verfügbar.';

  @override
  String get calendarTaskShareMissingRecipient =>
      'Wähle einen Chat zum Teilen aus.';

  @override
  String get calendarTaskShareServiceUnavailable =>
      'Kalenderfreigabe ist nicht verfügbar.';

  @override
  String get calendarTaskShareSendFailed =>
      'Aufgabe konnte nicht geteilt werden.';

  @override
  String get calendarTaskShareSuccess => 'Aufgabe geteilt.';

  @override
  String get commonTimeJustNow => 'Gerade eben';

  @override
  String commonTimeMinutesAgo(int count) {
    return 'vor $count Min.';
  }

  @override
  String commonTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'n',
      one: '',
    );
    return 'vor $count Stunde$_temp0';
  }

  @override
  String commonTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'en',
      one: '',
    );
    return 'vor $count Tag$_temp0';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'n',
      one: '',
    );
    return 'vor $count Woche$_temp0';
  }

  @override
  String get commonTimeMonthsAgo => 'Vor Monaten';

  @override
  String get connectivityStatusConnected => 'Verbunden';

  @override
  String get connectivityStatusConnecting => 'Verbinden...';

  @override
  String get connectivityStatusNotConnected => 'Nicht verbunden.';

  @override
  String get connectivityStatusFailed => 'Verbindung fehlgeschlagen.';

  @override
  String get commonShare => 'Teilen';

  @override
  String get commonRecipients => 'Empfänger';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => 'Besitzer';

  @override
  String commonDurationMinutes(int count) {
    return '$count Min.';
  }

  @override
  String commonDurationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'n',
      one: '',
    );
    return '$count Stunde$_temp0';
  }

  @override
  String commonDurationMinutesShort(int count) {
    return '$count Min.';
  }

  @override
  String commonDurationHoursShort(int count) {
    return '$count Std.';
  }

  @override
  String commonDateTimeLabel(String date, String time) {
    return '$date · $time';
  }

  @override
  String get calendarAvailabilityShareTitle => 'Verfügbarkeit teilen';

  @override
  String get calendarAvailabilityShareSubtitle =>
      'Wähle einen Zeitraum, bearbeite frei/beschäftigt und teile ihn dann.';

  @override
  String get calendarAvailabilityShareChatSubtitle =>
      'Wähle einen Zeitraum, bearbeite frei/beschäftigt und teile ihn in diesem Chat.';

  @override
  String get calendarAvailabilityShareRangeLabel => 'Zeitraum';

  @override
  String get calendarAvailabilityShareEditHint =>
      'Tippen zum Teilen, ziehen zum Anpassen oder frei/beschäftigt umschalten.';

  @override
  String get calendarAvailabilityShareSavePreset => 'Als Vorgabe speichern';

  @override
  String get calendarAvailabilitySharePresetNameTitle =>
      'Frei/Belegt-Blatt speichern';

  @override
  String get calendarAvailabilitySharePresetNameLabel => 'Name';

  @override
  String get calendarAvailabilitySharePresetNameHint => 'Teamzeiten';

  @override
  String get calendarAvailabilitySharePresetNameMissing =>
      'Gib einen Namen ein, um dieses Blatt zu speichern.';

  @override
  String get calendarAvailabilityShareInvalidRange =>
      'Wähle einen gültigen Zeitraum zum Teilen.';

  @override
  String get calendarAvailabilityShareMissingJid =>
      'Kalenderfreigabe ist nicht verfügbar.';

  @override
  String get calendarAvailabilityShareRecipientsRequired =>
      'Wähle mindestens einen Empfänger aus.';

  @override
  String get calendarAvailabilityShareMissingChats => 'Keine Chats verfügbar.';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable =>
      'Verfügbarkeit kann nicht an Notizen gesendet werden.';

  @override
  String get calendarAvailabilityShareSuccess => 'Verfügbarkeit geteilt.';

  @override
  String get calendarAvailabilityShareFailed =>
      'Verfügbarkeit konnte nicht geteilt werden.';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      'Die Zeitzone dieses Kalenders konnte nicht aufgelöst werden. Es wurde nichts gesendet.';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime =>
      'Verfügbarkeit kann nur mit absoluten Datums- und Zeitangaben geteilt werden.';

  @override
  String get calendarAvailabilitySharePartialFailure =>
      'Einige Freigaben konnten nicht gesendet werden.';

  @override
  String get calendarAvailabilitySharePresetLabel => 'Neueste Blätter';

  @override
  String get calendarAvailabilitySharePresetEmpty =>
      'Noch keine aktuellen Blätter.';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return 'Geteilt $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty =>
      'Keine Verfügbarkeitsintervalle.';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return 'und $count weitere';
  }

  @override
  String get calendarTaskTitleRequired =>
      'Gib einen Aufgabentitel ein, bevor du fortfährst.';

  @override
  String calendarTaskTitleTooLong(int max) {
    return 'Der Aufgabentitel ist zu lang. Bitte verwende weniger als $max Zeichen.';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return 'Aufgabentitel sind auf $max Zeichen begrenzt. Kürze diesen Text oder verschiebe Details vor dem Speichern in die Beschreibung.';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit Zeichen';
  }

  @override
  String get axiVersionWelcomeTitle => 'Willkommen bei Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle => 'Kalendersynchronisierung';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      'Kalender-Schnappschuss nicht verfugbar. Exportiere dein Kalender-JSON von einem anderen Gerat und importiere es hier zur Wiederherstellung.';

  @override
  String get calendarSyncWarningArchiveTitle => 'Kalendersynchronisierung';

  @override
  String get calendarSyncWarningArchiveMessage =>
      'Kalenderverlauf-Synchronisierung unvollstandig. Axichat versucht es automatisch erneut.';

  @override
  String commonLabelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => 'Angefragte Zeit';

  @override
  String get calendarAvailabilityShareFallback => 'Verfügbarkeit geteilt';

  @override
  String get calendarAvailabilityRequestFallback => 'Verfügbarkeitsanfrage';

  @override
  String get calendarAvailabilityResponseAcceptedFallback =>
      'Verfügbarkeit akzeptiert';

  @override
  String get calendarAvailabilityResponseDeclinedFallback =>
      'Verfügbarkeit abgelehnt';

  @override
  String get calendarFreeBusyFree => 'Frei';

  @override
  String get calendarFreeBusyBusy => 'Belegt';

  @override
  String get calendarFreeBusyTentative => 'Vorläufig';

  @override
  String get calendarFreeBusyEditTitle => 'Verfugbarkeit bearbeiten';

  @override
  String get calendarFreeBusyEditSubtitle => 'Passe Zeitraum und Status an.';

  @override
  String get calendarFreeBusyToggleLabel => 'Frei/Belegt';

  @override
  String get calendarFreeBusySplitLabel => 'Teilen';

  @override
  String get calendarFreeBusySplitTooltip => 'Segment teilen';

  @override
  String get calendarFreeBusyMarkFree => 'Als frei markieren';

  @override
  String get calendarFreeBusyMarkBusy => 'Als belegt markieren';

  @override
  String get calendarFreeBusyRangeLabel => 'Zeitraum';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday, $day';
  }

  @override
  String get calendarFragmentChecklistLabel => 'Checkliste';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return 'Checkliste: $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return 'Checkliste: $summary und $count weitere';
  }

  @override
  String get calendarFragmentRemindersLabel => 'Erinnerungen';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return 'Beginn: $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return 'Frist: $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return 'Erinnerungen: $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => 'Ereignis ohne Titel';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (Tagesereignis: $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (Fenster: $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => 'Kritischer Pfad';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return 'Kritischer Pfad: $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total erledigt';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (Kritischer Pfad: $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (Verfugbarkeit: $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return 'Verfugbarkeit: $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count mehr';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value %';
  }

  @override
  String get commonStart => 'Beginn';

  @override
  String get commonEnd => 'Ende';

  @override
  String get commonSelectStart => 'Start auswahlen';

  @override
  String get commonSelectEnd => 'Ende auswahlen';

  @override
  String get commonTimeLabel => 'Zeit';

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
    return '$head und $tail';
  }

  @override
  String get calendarAlarmsTitle => 'Alarme';

  @override
  String get calendarAlarmsHelper =>
      'Erinnerungen werden als Anzeigealarme exportiert.';

  @override
  String get calendarAlarmsEmpty => 'Noch keine Alarme';

  @override
  String get calendarAlarmAddTooltip => 'Alarm hinzufügen';

  @override
  String get calendarAlarmRemoveTooltip => 'Alarm entfernen';

  @override
  String calendarAlarmItemLabel(int index) {
    return 'Erinnerung $index';
  }

  @override
  String get calendarAlarmActionLabel => 'Aktion';

  @override
  String get calendarAlarmActionDisplay => 'Anzeige';

  @override
  String get calendarAlarmActionAudio => 'Ton';

  @override
  String get calendarAlarmActionEmail => 'E-Mail';

  @override
  String get calendarAlarmActionProcedure => 'Prozedur';

  @override
  String get calendarAlarmActionProcedureHelper =>
      'Aktionen für Prozeduralarme werden nicht importiert.';

  @override
  String get calendarAlarmTriggerLabel => 'Auslöser';

  @override
  String get calendarAlarmTriggerRelative => 'Relativ';

  @override
  String get calendarAlarmTriggerAbsolute => 'Absolut';

  @override
  String get calendarAlarmAbsolutePlaceholder => 'Datum und Uhrzeit auswählen';

  @override
  String get calendarAlarmRelativeToLabel => 'Bezogen auf';

  @override
  String get calendarAlarmRelativeToStart => 'Beginn';

  @override
  String get calendarAlarmRelativeToEnd => 'Ende';

  @override
  String get calendarAlarmDirectionLabel => 'Richtung';

  @override
  String get calendarAlarmDirectionBefore => 'Vor';

  @override
  String get calendarAlarmDirectionAfter => 'Nach';

  @override
  String get calendarAlarmOffsetLabel => 'Versatz';

  @override
  String get calendarAlarmOffsetHint => 'Menge';

  @override
  String get calendarAlarmRepeatLabel => 'Wiederholen';

  @override
  String get calendarAlarmRepeatCountHint => 'Mal';

  @override
  String get calendarAlarmRepeatEveryLabel => 'Alle';

  @override
  String get calendarAlarmRecipientsLabel => 'Empfänger';

  @override
  String get calendarAlarmRecipientAddressHint => 'E-Mail hinzufügen';

  @override
  String get calendarAlarmRecipientNameHint => 'Name (optional)';

  @override
  String get calendarAlarmRecipientRemoveTooltip => 'Empfänger entfernen';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => 'Bestätigt';

  @override
  String get calendarAlarmUnitMinutes => 'Minuten';

  @override
  String get calendarAlarmUnitHours => 'Stunden';

  @override
  String get calendarAlarmUnitDays => 'Tage';

  @override
  String get calendarAlarmUnitWeeks => 'Wochen';

  @override
  String get taskShareTitleFallback => 'Unbenannte Aufgabe';

  @override
  String taskShareTitleLabel(String title) {
    return 'Aufgabe \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return 'Aufgabe \"$title\" ($qualifiers)';
  }

  @override
  String get taskShareQualifierDone => 'erledigt';

  @override
  String get taskSharePriorityImportant => 'wichtig';

  @override
  String get taskSharePriorityUrgent => 'dringend';

  @override
  String get taskSharePriorityCritical => 'kritisch';

  @override
  String taskShareLocationClause(String location) {
    return ' in $location';
  }

  @override
  String get taskShareScheduleNoTime => ' ohne feste Zeit';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' am $date von $startTime bis $endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' von $startDateTime bis $endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' am $date um $time für $duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' am $date um $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' endet $dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' jeden zweiten Tag';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: 'Tag',
    );
    return ' jeden $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochentage',
      one: 'Wochentag',
    );
    return ' jeden $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochen',
      one: 'Woche',
    );
    return ' jede $_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Monate',
      one: 'Monat',
    );
    return ' jeden $_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' jedes zweite Jahr';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Jahre',
      one: 'Jahr',
    );
    return ' jedes $_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' am $days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' bis $date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' für $count Vorkommnisse';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return ', fällig bis $dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' Notizen: $notes.';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' Änderungen: $changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return 'verschieben nach $dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return 'für $duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return 'endet um $dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return 'Priorität $priority';
  }

  @override
  String get taskShareOverrideCancelled => 'abgesagt';

  @override
  String get taskShareOverrideDone => 'erledigt';

  @override
  String taskShareOverrideRenameTo(String title) {
    return 'umbenennen in \"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return 'Notizen \"$notes\"';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return 'Ort \"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => 'keine Änderungen';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return 'Am $dateTime: $actions';
  }

  @override
  String get calendarTaskCopiedToClipboard =>
      'Aufgabe in die Zwischenablage kopiert';

  @override
  String get calendarTaskSplitRequiresSchedule =>
      'Aufgabe muss geplant sein, um geteilt zu werden.';

  @override
  String get calendarTaskSplitTooShort => 'Aufgabe ist zu kurz zum Teilen.';

  @override
  String get calendarTaskSplitUnable =>
      'Aufgabe kann zu diesem Zeitpunkt nicht geteilt werden.';

  @override
  String get calendarDayEventsLabel => 'Tagesereignisse';

  @override
  String get calendarCompletedLabel => 'Abgeschlossen';

  @override
  String get calendarDeadlineDueToday => 'Fallig heute';

  @override
  String get calendarDeadlineDueTomorrow => 'Fallig morgen';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_aufgaben';

  @override
  String get chatTaskViewTitle => 'Aufgabendetails';

  @override
  String get chatTaskViewSubtitle => 'Kalenderanhang.';

  @override
  String get chatTaskViewPreviewLabel => 'Vorschau';

  @override
  String get chatTaskViewActionsLabel => 'Aufgabenaktionen';

  @override
  String get chatTaskViewCopyLabel => 'In den Kalender kopieren';

  @override
  String get chatTaskCopyTitle => 'Aufgabe kopieren';

  @override
  String get chatTaskCopySubtitle =>
      'Wahle aus, welche Kalender sie erhalten sollen.';

  @override
  String get chatTaskCopyPreviewLabel => 'Vorschau';

  @override
  String get chatTaskCopyCalendarsLabel => 'Kalender';

  @override
  String get chatTaskCopyPersonalLabel =>
      'Zum personlichen Kalender hinzufugen';

  @override
  String get chatTaskCopyChatLabel => 'Zum Chat-Kalender hinzufugen';

  @override
  String get chatTaskCopyConfirmLabel => 'Kopieren';

  @override
  String get chatTaskCopyMissingSelectionMessage =>
      'Wahle mindestens einen Kalender aus.';

  @override
  String get chatCriticalPathCopyTitle => 'Kritischen Pfad kopieren';

  @override
  String get chatCriticalPathCopySubtitle =>
      'Wahle aus, welche Kalender ihn erhalten sollen.';

  @override
  String get chatCriticalPathCopyPreviewLabel => 'Vorschau';

  @override
  String get chatCriticalPathCopyCalendarsLabel => 'Kalender';

  @override
  String get chatCriticalPathCopyPersonalLabel =>
      'Zum personlichen Kalender hinzufugen';

  @override
  String get chatCriticalPathCopyChatLabel => 'Zum Chat-Kalender hinzufugen';

  @override
  String get chatCriticalPathCopyConfirmLabel => 'Kopieren';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage =>
      'Wahle mindestens einen Kalender aus.';

  @override
  String get chatCriticalPathCopyUnavailableMessage =>
      'Kalender ist nicht verfugbar.';

  @override
  String get chatCriticalPathCopySuccessMessage => 'Kritischer Pfad kopiert.';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => 'Angezeigte Nachrichten';

  @override
  String get chatFilterDirectOnlyLabel => 'Nur direkt';

  @override
  String get chatFilterAllLabel => 'Alle';

  @override
  String get calendarFragmentTaskLabel => 'Aufgabe';

  @override
  String get calendarFragmentDayEventLabel => 'Ganztagstermin';

  @override
  String get calendarFragmentFreeBusyLabel => 'Frei/belegt';

  @override
  String get calendarFragmentAvailabilityLabel => 'Verfügbarkeit';

  @override
  String get calendarFragmentScheduledLabel => 'Geplant';

  @override
  String get calendarFragmentDueLabel => 'Fällig';

  @override
  String get calendarFragmentUntitledLabel => 'Unbenannt';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'und $count weitere',
      one: 'und 1 weitere',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => ': ';

  @override
  String get commonUnknownLabel => 'Unbekannt';

  @override
  String get commonYesLabel => 'Ja';

  @override
  String get commonNoLabel => 'Nein';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => 'Absenderadresse';

  @override
  String get chatMessageEncrypted => 'Verschlüsselte Nachricht';

  @override
  String get chatMessageUnencrypted => 'Unverschlüsselte Nachricht';

  @override
  String get chatMessageDetailsMetadataLabel => 'Nachrichtenmetadaten';

  @override
  String get chatMessageDetailsHeadersLabel => 'Roh-Header';

  @override
  String get chatMessageDetailsHeadersActionLabel => 'Header anzeigen';

  @override
  String get chatMessageDetailsHeadersNote =>
      'Header werden aus der ursprunglichen RFC822-Nachricht geladen.';

  @override
  String get chatMessageDetailsHeadersLoadingLabel =>
      'Header werden geladen...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel =>
      'Header nicht verfugbar.';

  @override
  String get chatMessageDetailsDebugDumpLabel => 'Delta-Debug-Dump';

  @override
  String get chatMessageDetailsDebugDumpActionLabel => 'Debug-Dump anzeigen';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      'Zeigt in Axichat gespeicherte Felder und Deltas geparste Nachrichtenlast. Dies ist nicht die vollstandige rohe MIME-Quelle.';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel =>
      'Debug-Dump wird geladen...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel =>
      'Debug-Dump nicht verfugbar.';

  @override
  String get chatMessageDetailsStanzaIdLabel => 'Stanza-ID';

  @override
  String get chatMessageDetailsOriginIdLabel => 'Origin-ID';

  @override
  String get chatMessageDetailsOccupantIdLabel => 'Occupant-ID';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'Delta-Konto-ID';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'Delta-Nachrichten-ID';

  @override
  String get chatMessageDetailsLocalIdLabel => 'Lokale Nachrichten-ID';

  @override
  String get chatCalendarFragmentShareDeniedMessage =>
      'Kalenderkarten sind fur deine Rolle in diesem Raum deaktiviert.';

  @override
  String get chatAvailabilityRequestAccountMissingMessage =>
      'Verfugbarkeitsanfragen sind derzeit nicht verfugbar.';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage =>
      'Verfugbarkeit ist fur E-Mail-Chats nicht verfugbar.';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage =>
      'Der Zeitraum der Verfugbarkeitsanfrage ist ungultig.';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage =>
      'Kalender ist nicht verfugbar.';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      'Chat-Kalender ist nicht verfugbar.';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => 'Angeforderte Zeit';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => 'CC';

  @override
  String get chatEmailDeliveryInfoLabel => 'E-Mail-Zustellung';

  @override
  String get chatInviteRoomFallbackLabel => 'Gruppenchat';

  @override
  String get chatInviteBodyLabel =>
      'Du wurdest zu einem Gruppenchat eingeladen';

  @override
  String get chatInviteRevokedLabel => 'Einladung widerrufen';

  @override
  String get chatInviteAcceptedLabel => 'Einladung angenommen';

  @override
  String chatInviteActionLabel(String roomName) {
    return 'Beitreten \'$roomName\'';
  }

  @override
  String get chatInviteActionFallbackLabel => 'Beitreten';

  @override
  String get chatInviteConfirmTitle => 'Einladung annehmen?';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return 'Beitreten \'$roomName\'?';
  }

  @override
  String get chatInviteConfirmLabel => 'Annehmen';

  @override
  String get chatChooseTextToAddHint =>
      'Wahle einen Teil der Nachricht aus, um ihn an den Kalender zu senden, oder bearbeite ihn zuerst.';

  @override
  String get chatAttachmentAutoDownloadLabel =>
      'Anhänge automatisch herunterladen';

  @override
  String get chatAttachmentAutoDownloadHintOn =>
      'Anhange in diesem Chat werden automatisch heruntergeladen.';

  @override
  String get chatAttachmentAutoDownloadHintOff =>
      'Anhange werden blockiert, bis du sie bestatigst.';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 Datei: $filename ($size)';
  }

  @override
  String get chatAttachmentFallbackLabel => 'Anhang';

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
      'Anhang uberschreitet das Serverlimit.';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return 'Anhang uberschreitet das Serverlimit ($limit).';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label: \"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => 'Ungelesen';

  @override
  String get chatEmailEncryptionStatusLabel =>
      'E-Mails sind Ende-zu-Ende-verschlüsselt.';

  @override
  String get messageErrorServiceUnavailableTooltip =>
      'Der Dienst meldete ein vorubergehendes Problem.';

  @override
  String get messageErrorServiceUnavailable => 'Dienst nicht verfugbar';

  @override
  String get messageErrorServerNotFound => 'Server nicht gefunden';

  @override
  String get messageErrorServerTimeout => 'Serverzeituberschreitung';

  @override
  String get messageErrorUnknown => 'Unbekannter Fehler';

  @override
  String get messageErrorNotEncryptedForDevice =>
      'Nicht fur dieses Gerat verschlusselt';

  @override
  String get messageErrorMalformedKey =>
      'Fehlerhafter Verschlusselungsschlussel';

  @override
  String get messageErrorUnknownSignedPrekey => 'Unbekannter signierter Prekey';

  @override
  String get messageErrorNoDeviceSession => 'Keine Geratesitzung';

  @override
  String get messageErrorSkippingTooManyKeys =>
      'Zu viele Schlussel ubersprungen';

  @override
  String get messageErrorInvalidHmac => 'Ungultiges HMAC';

  @override
  String get messageErrorMalformedCiphertext => 'Fehlerhafter Geheimtext';

  @override
  String get messageErrorNoKeyMaterial => 'Fehlendes Schlusselmaterial';

  @override
  String get messageErrorNoDecryptionKey =>
      'Fehlender Entschlusselungsschlussel';

  @override
  String get messageErrorInvalidKex => 'Ungultiger Schlusselaustausch';

  @override
  String get messageErrorUnknownOmemo => 'Unbekannter OMEMO-Fehler';

  @override
  String get messageErrorInvalidAffixElements => 'Ungultige Affix-Elemente';

  @override
  String get messageErrorEmptyDeviceList => 'Leere Gerateliste';

  @override
  String get messageErrorOmemoUnsupported => 'OMEMO nicht unterstutzt';

  @override
  String get messageErrorEncryptionFailure => 'Verschlusselung fehlgeschlagen';

  @override
  String get messageErrorInvalidEnvelope => 'Ungultiger Umschlag';

  @override
  String get messageErrorFileDownloadFailure => 'Dateidownload fehlgeschlagen';

  @override
  String get messageErrorFileUploadFailure => 'Dateiupload fehlgeschlagen';

  @override
  String get messageErrorFileDecryptionFailure =>
      'Dateientschlusselung fehlgeschlagen';

  @override
  String get messageErrorFileEncryptionFailure =>
      'Dateiverschlusselung fehlgeschlagen';

  @override
  String get messageErrorPlaintextFileInOmemo =>
      'Klartextdatei in OMEMO-Nachricht';

  @override
  String get chatEmailDeliveryFailed => 'E-Mail fehlgeschlagen';

  @override
  String get chatXmppDeliveryFailed => 'XMPP fehlgeschlagen';

  @override
  String get chatDeliveryKnownXmpp =>
      'Dieser Kontakt nutzt XMPP. Versuche es damit.';

  @override
  String get chatDeliveryTryXmpp =>
      'Wenn dieser Kontakt XMPP nutzt, versuche es damit.';

  @override
  String get chatDeliveryKnownEmail =>
      'Dieser Kontakt nutzt E-Mail. Versuche es damit.';

  @override
  String get chatDeliveryTryEmail =>
      'Wenn dieser Kontakt unter dieser Adresse E-Mails empfängt, versuche es per E-Mail.';

  @override
  String get messageErrorEmailSendFailure => 'E-Mail-Versand fehlgeschlagen';

  @override
  String get messageErrorEmailAttachmentTooLarge => 'E-Mail-Anhang zu gross';

  @override
  String get messageErrorEmailRecipientRejected => 'E-Mail-Empfanger abgelehnt';

  @override
  String get messageErrorEmailAuthenticationFailed =>
      'E-Mail-Authentifizierung fehlgeschlagen';

  @override
  String get messageErrorEmailBounced => 'E-Mail unzustellbar';

  @override
  String get messageErrorEmailThrottled => 'E-Mail gedrosselt';

  @override
  String get messageErrorNotDelivered => 'Nicht zugestellt';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat konnte die Verschlüsselungsschlüssel dieses Geräts nicht veröffentlichen. Stelle die Verbindung wieder her und versuche es erneut.';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      'Für diesen Empfänger sind keine verwendbaren Verschlüsselungsgeräte veröffentlicht. Die Person muss möglicherweise einen OMEMO-fähigen Client öffnen.';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      'Die Verschlüsselungsschlüssel des Empfängers konnten nicht abgerufen werden. Versuche es in Kürze erneut.';

  @override
  String get messageErrorOmemoUntrustedDevice =>
      'Der Empfänger hat ein nicht vertrauenswürdiges Verschlüsselungsgerät.';

  @override
  String get messageErrorOmemoCompromisedDevice =>
      'Der Empfänger hat ein als kompromittiert markiertes Gerät.';

  @override
  String get chatEmailResendFailedDetails =>
      'E-Mail konnte nicht erneut gesendet werden.';

  @override
  String get authEnableXmppOrSmtp =>
      'Aktiviere XMPP oder SMTP, um fortzufahren.';

  @override
  String get authUsernamePasswordMismatch =>
      'Gib deinen Benutzernamen und dein Passwort ein.';

  @override
  String get authStoredCredentialsOutdated =>
      'Gespeicherte Anmeldedaten sind veraltet. Bitte manuell anmelden.';

  @override
  String get authMissingDatabaseSecrets =>
      'Lokale Datenbank-Geheimnisse fehlen für dieses Konto. Axichat kann deine bestehenden Chats nicht öffnen. Stelle die ursprüngliche Installation wieder her oder setze lokale Daten zurück, um fortzufahren.';

  @override
  String get authInvalidCredentials =>
      'Falscher Benutzername oder falsches Passwort';

  @override
  String get authGenericError => 'Fehler. Bitte später erneut versuchen.';

  @override
  String get authConnectionUnavailable =>
      'Verbindung nicht möglich. Überprüfe deine Internetverbindung und versuche es erneut.';

  @override
  String get authStorageLocked =>
      'Der Speicher ist durch eine andere Axichat-Instanz gesperrt. Schließe andere Fenster oder Prozesse und versuche es erneut.';

  @override
  String get authCredentialStorageUnavailable =>
      'Der sichere Anmeldedatenspeicher ist nicht verfügbar. Starte Axichat neu, um es erneut zu versuchen.';

  @override
  String get authLoginCredentialsStorageFailed =>
      'Dieses Gerät konnte die Anmeldedaten nicht speichern. Wenn du die App das nächste Mal öffnest, musst du dich möglicherweise erneut anmelden.';

  @override
  String get authEmailServerUnreachable =>
      'E-Mail-Server nicht erreichbar. Bitte versuche es erneut.';

  @override
  String get authEmailSetupFailed =>
      'E-Mail-Einrichtung fehlgeschlagen. Bitte versuche es erneut.';

  @override
  String get authEmailPasswordMissing =>
      'Gespeichertes E-Mail-Passwort fehlt. Bitte melde dich manuell an.';

  @override
  String get authEmailAuthFailed =>
      'E-Mail-Authentifizierung fehlgeschlagen. Bitte melde dich erneut an.';

  @override
  String get signupContactAdmin =>
      'Bei der Registrierung ist ein Fehler aufgetreten. Bitte wende dich an deinen Serveradministrator.';

  @override
  String get signupFailedTryAgain =>
      'Registrierung fehlgeschlagen, versuche es später erneut.';

  @override
  String get authPasswordMismatch => 'Neue Passwörter stimmen nicht überein.';

  @override
  String get authPasswordChangeEmailNotReady =>
      'Verbinde dein E-Mail-Konto, bevor du dein Passwort änderst.';

  @override
  String get authPasswordChangeDisabled =>
      'Passwortänderungen sind für dieses Konto deaktiviert.';

  @override
  String get authPasswordChangeRejected =>
      'Aktuelles Passwort ist falsch oder das neue Passwort erfüllt die Serveranforderungen nicht.';

  @override
  String get authPasswordChangeFailed =>
      'Passwort konnte nicht geändert werden. Bitte später erneut versuchen.';

  @override
  String get authPasswordChangeSuccess => 'Passwort erfolgreich geändert.';

  @override
  String get authPasswordChangeReconnectPending =>
      'Passwort geändert. E-Mail verbindet sich im Hintergrund erneut.';

  @override
  String get authPasswordIncorrect =>
      'Falsches Passwort. Bitte versuche es erneut.';

  @override
  String get authDeviceOnlyPasswordUnavailable =>
      'Das geräteverwaltete Passwort ist auf diesem Gerät nicht verfügbar. Eine Kontowiederherstellung ist nicht möglich.';

  @override
  String get authAccountNotFound => 'Konto nicht gefunden.';

  @override
  String get authAccountAlreadyExists => 'Konto existiert bereits.';

  @override
  String get authAccountDeletionDisabled =>
      'Kontolöschung ist für dieses Konto deaktiviert.';

  @override
  String get authSelfHostedAccountDeletionNotice =>
      'Wende dich an deinen Serveradministrator, um dieses selbst gehostete Konto zu löschen.';

  @override
  String get authAccountDeletionFailed =>
      'Konto konnte nicht gelöscht werden. Bitte später erneut versuchen.';

  @override
  String get authDemoModeFailed =>
      'Demomodus konnte nicht gestartet werden. Bitte versuche es erneut.';

  @override
  String authLoginBackoff(Object seconds) {
    return 'Zu viele Versuche. Warte $seconds Sekunden, bevor du es erneut versuchst.';
  }

  @override
  String get signupAvatarCropTitle => 'Zuschneiden & Fokus';

  @override
  String get signupAvatarCropHint =>
      'Nur der Bereich innerhalb des Kreises erscheint im endgültigen Avatar.';

  @override
  String get xmppOperationPubSubBookmarksStart =>
      'Lesezeichen werden synchronisiert...';

  @override
  String get xmppOperationPubSubBookmarksSuccess =>
      'Lesezeichen synchronisiert';

  @override
  String get xmppOperationPubSubBookmarksFailure =>
      'Synchronisierung der Lesezeichen fehlgeschlagen';

  @override
  String get xmppOperationPubSubConversationsStart =>
      'Chatliste wird synchronisiert...';

  @override
  String get xmppOperationPubSubConversationsSuccess =>
      'Chatliste synchronisiert';

  @override
  String get xmppOperationPubSubConversationsFailure =>
      'Synchronisierung der Chatliste fehlgeschlagen';

  @override
  String get xmppOperationPubSubDraftsStart =>
      'Entwürfe werden synchronisiert...';

  @override
  String get xmppOperationPubSubDraftsSuccess => 'Entwürfe synchronisiert';

  @override
  String get xmppOperationPubSubDraftsFailure =>
      'Synchronisierung der Entwürfe fehlgeschlagen';

  @override
  String get xmppOperationDraftSaveStart => 'Entwurf wird gespeichert...';

  @override
  String get xmppOperationDraftSaveSuccess => 'Entwurf gespeichert';

  @override
  String get xmppOperationDraftSaveFailure =>
      'Speichern des Entwurfs fehlgeschlagen';

  @override
  String get xmppOperationPubSubSpamStart => 'Spamliste wird synchronisiert...';

  @override
  String get xmppOperationPubSubSpamSuccess => 'Spamliste synchronisiert';

  @override
  String get xmppOperationPubSubSpamFailure =>
      'Synchronisierung der Spamliste fehlgeschlagen';

  @override
  String get xmppOperationPubSubEmailBlocklistStart =>
      'E-Mail-Sperrliste wird synchronisiert...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess =>
      'E-Mail-Sperrliste synchronisiert';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure =>
      'Synchronisierung der E-Mail-Sperrliste fehlgeschlagen';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart =>
      'Kalender wird synchronisiert...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess =>
      'Kalender synchronisiert';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure =>
      'Synchronisierung des Kalenders fehlgeschlagen';

  @override
  String get xmppOperationPubSubAvatarMetadataStart =>
      'Avatardetails werden synchronisiert...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess =>
      'Avatardetails synchronisiert';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure =>
      'Synchronisierung der Avatardetails fehlgeschlagen';

  @override
  String get xmppOperationPubSubFetchStart =>
      'Kontoaktualisierungen werden synchronisiert...';

  @override
  String get xmppOperationPubSubFetchSuccess =>
      'Kontoaktualisierungen synchronisiert';

  @override
  String get xmppOperationPubSubFetchFailure =>
      'Synchronisierung der Kontoaktualisierungen fehlgeschlagen';

  @override
  String get xmppOperationMamLoginStart =>
      'Nachrichten werden synchronisiert...';

  @override
  String get xmppOperationMamLoginSuccess => 'Nachrichten synchronisiert';

  @override
  String get xmppOperationMamLoginFailure =>
      'Nachrichtensynchronisierung fehlgeschlagen';

  @override
  String get xmppOperationMamGlobalStart =>
      'Gesamter Verlauf wird synchronisiert...';

  @override
  String get xmppOperationMamGlobalSuccess => 'Verlauf synchronisiert';

  @override
  String get xmppOperationMamGlobalFailure =>
      'Verlaufssynchronisierung fehlgeschlagen';

  @override
  String get xmppOperationMamMucStart => 'Raumverlauf wird synchronisiert...';

  @override
  String get xmppOperationMamMucSuccess => 'Raumverlauf synchronisiert';

  @override
  String get xmppOperationMamMucFailure =>
      'Synchronisierung des Raumverlaufs fehlgeschlagen';

  @override
  String get xmppOperationMamFetchStart =>
      'Archivierte Nachrichten werden abgerufen...';

  @override
  String get xmppOperationMamFetchSuccess => 'Archiv abgerufen';

  @override
  String get xmppOperationMamFetchFailure => 'Abruf des Archivs fehlgeschlagen';

  @override
  String get xmppOperationMucCreateStart => 'Raum wird erstellt...';

  @override
  String get xmppOperationMucCreateSuccess => 'Raum erstellt';

  @override
  String get xmppOperationMucCreateFailure => 'Raumerstellung fehlgeschlagen';

  @override
  String get xmppOperationMucJoinStart => 'Raum wird beigetreten...';

  @override
  String get xmppOperationMucJoinSuccess => 'Raum beigetreten';

  @override
  String get xmppOperationMucJoinFailure => 'Beitritt zum Raum fehlgeschlagen';

  @override
  String get xmppOperationMucAvatarUpdateStart =>
      'Raumavatar wird aktualisiert...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess => 'Raumavatar aktualisiert';

  @override
  String get xmppOperationMucAvatarUpdateFailure =>
      'Aktualisierung des Raumavatars fehlgeschlagen';

  @override
  String get xmppOperationSelfAvatarPublishStart =>
      'Avatar wird veröffentlicht...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => 'Avatar veröffentlicht';

  @override
  String get xmppOperationSelfAvatarPublishFailure =>
      'Veröffentlichung des Avatars fehlgeschlagen';

  @override
  String get xmppOperationOmemoInitializationStart =>
      'Verschlüsselung wird vorbereitet...';

  @override
  String get xmppOperationOmemoInitializationSuccess =>
      'Verschlüsselung bereit';

  @override
  String get xmppOperationOmemoInitializationFailure =>
      'Einrichtung der Verschlüsselung fehlgeschlagen';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart =>
      'Verschlüsselungsgerät wird aktualisiert...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess =>
      'Verschlüsselungsgerät aktualisiert';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure =>
      'Aktualisierung des Verschlüsselungsgeräts fehlgeschlagen';

  @override
  String get xmppOperationOmemoDeviceRefreshStart =>
      'Verschlüsselungsgeräte werden aktualisiert...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess =>
      'Verschlüsselungsgeräte aktualisiert';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure =>
      'Aktualisierung der Verschlüsselungsgeräte fehlgeschlagen';

  @override
  String get xmppOperationOmemoSessionStart =>
      'Sichere Sitzung wird vorbereitet...';

  @override
  String get xmppOperationOmemoSessionSuccess => 'Sichere Sitzung bereit';

  @override
  String get xmppOperationOmemoSessionFailure =>
      'Einrichtung der sicheren Sitzung fehlgeschlagen';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label ($succeeded/$total)';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart =>
      'Verschlüsselungs-Pre-Keys werden rotiert...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess =>
      'Verschlüsselungs-Pre-Keys rotiert';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure =>
      'Rotation der Verschlüsselungs-Pre-Keys fehlgeschlagen';

  @override
  String get chatCapabilityReadReceipts => 'Lesebestätigungen';

  @override
  String get chatCapabilityTypingIndicators => 'Schreibanzeigen';

  @override
  String get chatCapabilityMessageHistory => 'Nachrichtenverlauf';

  @override
  String get chatCapabilityGroupChat => 'Gruppenchat';

  @override
  String get chatSettingsCapabilitiesTitle => 'Funktionen';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return 'Zuletzt geprüft: $timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => 'Keine Funktionen gemeldet';

  @override
  String get commonChange => 'Ändern';

  @override
  String get commonRefresh => 'Aktualisieren';

  @override
  String get authForgotUsernameOrPassword =>
      'Benutzername oder Passwort vergessen?';

  @override
  String get authAccountRepairRequired =>
      'Kontoreparatur erforderlich. Wende dich an den Support oder deinen Serveradministrator.';

  @override
  String get authIdempotencyConflict =>
      'Diese Anfrage passt nicht mehr zum vorherigen Versuch. Prüfe das Formular und versuche es erneut.';

  @override
  String get authRateLimited => 'Zu viele Versuche. Versuche es später erneut.';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat fliegt noch unter dem Radar, deshalb können axi.im-Konten nicht in der App erstellt werden.';

  @override
  String get recoveryTitle => 'Kontowiederherstellung';

  @override
  String get recoverySettingsTitle => 'Kontowiederherstellung';

  @override
  String get recoverySettingsDescription =>
      'Prüfe oder ändere die Wiederherstellungsmethoden für dieses axi.im-Konto.';

  @override
  String get recoverySettingsPasswordDescription =>
      'Gib dein Passwort ein, um die Kontowiederherstellung zu verwalten.';

  @override
  String get recoveryWelcomeTitle => 'Kontowiederherstellung einrichten';

  @override
  String get recoveryWelcomeDescription =>
      'Füge eine Wiederherstellungs-E-Mail oder Authenticator-App für Passwortzurücksetzungen hinzu.';

  @override
  String get recoveryAddEmailAction => 'Wiederherstellungs-E-Mail hinzufügen';

  @override
  String get recoveryAddTotpAction => 'Authenticator-App hinzufügen';

  @override
  String get recoverySkipForNow => 'Vorläufig überspringen';

  @override
  String get recoveryChooseMethod => 'Wiederherstellungsmethode wählen';

  @override
  String get recoveryEmailCodeAction => 'E-Mail-Code';

  @override
  String get recoveryAuthenticatorCodeAction => 'Authenticator-Code';

  @override
  String get recoveryUsernamePlaceholder => 'Benutzername oder axi.im-Adresse';

  @override
  String get recoveryAxiAccountRequired => 'Gib ein axi.im-Konto ein.';

  @override
  String get recoveryEmailPlaceholder => 'Wiederherstellungs-E-Mail';

  @override
  String get recoveryEmailRequired => 'Gib eine Wiederherstellungs-E-Mail ein.';

  @override
  String recoveryCodeLabel(int length) {
    return '$length-stelliger Code';
  }

  @override
  String get recoveryCodeRequired => 'Gib den Code ein.';

  @override
  String get recoveryCodeIncomplete => 'Gib den 6-stelligen Code ein.';

  @override
  String get recoveryNeutralEmailSent =>
      'Wenn Konto und Wiederherstellungs-E-Mail übereinstimmen, wurde ein Code gesendet. Prüfe deinen Posteingang und Spamordner.';

  @override
  String get recoveryAuthenticatorCodeHint =>
      'Gib den Code aus deiner Authenticator-App ein.';

  @override
  String get recoveryNewPasswordHint =>
      'Wähle ein neues Passwort für dieses Konto.';

  @override
  String get recoveryPasswordResetComplete =>
      'Passwort zurückgesetzt. Du kannst dich mit dem neuen Passwort anmelden.';

  @override
  String get recoveryRestartRequired =>
      'Starte die Kontowiederherstellung neu und versuche es erneut.';

  @override
  String get recoveryInvalidCode => 'Der Code ist ungültig.';

  @override
  String get recoveryChallengeExpired =>
      'Dieser Code ist abgelaufen. Starte diesen Schritt neu.';

  @override
  String get recoveryChallengeFailed =>
      'Zu viele falsche Codes. Starte diesen Schritt neu.';

  @override
  String get recoveryNotConfigured =>
      'Für dieses Konto ist keine Kontowiederherstellung eingerichtet.';

  @override
  String get recoveryGenericError =>
      'Kontowiederherstellung fehlgeschlagen. Versuche es erneut.';

  @override
  String get recoveryEmailTitle => 'Wiederherstellungs-E-Mail';

  @override
  String get recoveryTotpTitle => 'Authenticator-App';

  @override
  String get recoveryEnabled => 'Aktiviert';

  @override
  String get recoveryNotSet => 'Nicht eingerichtet';

  @override
  String get recoveryEmailSetupCodeHint =>
      'Gib den Code ein, der an deine Wiederherstellungs-E-Mail gesendet wurde. Prüfe auch den Spamordner.';

  @override
  String get recoveryTotpSetupHint =>
      'Füge dieses Geheimnis deiner Authenticator-App hinzu und gib dann den 6-stelligen Code ein.';

  @override
  String get recoveryTotpSetupStartHint =>
      'Erzeuge ein Authenticator-Geheimnis für dieses Konto und gib dann den 6-stelligen Code aus deiner App ein.';

  @override
  String get recoveryCreateNewTotpAction => 'Neu erstellen';

  @override
  String get recoveryRemoveEmailTitle => 'Wiederherstellungs-E-Mail entfernen';

  @override
  String get recoveryRemoveTotpTitle => 'Authenticator-App entfernen';

  @override
  String get recoveryRemoveConfirmMessage =>
      'Diese Wiederherstellungsmethode entfernen?';

  @override
  String get calendarSyncedReminderNoticeTitle =>
      'Erinnerungsalarme deaktiviert';

  @override
  String get calendarSyncedReminderNoticeMessage =>
      'Erlaube Benachrichtigungen, um Erinnerungen zu erhalten.';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      'Erlaube „Wecker und Erinnerungen“, damit du auch bei geschlossener Axichat-App Erinnerungen erhältst.';

  @override
  String get calendarSyncedReminderEnableAction => 'Aktivieren';

  @override
  String get calendarReminderLimitedTitle => 'Erinnerungen eingeschränkt';

  @override
  String get calendarReminderCapacityMessage =>
      'Auf diesem Gerät ist nicht für alle Erinnerungen Platz. Öffne Axichat regelmäßig, um weitere einzuplanen, sobald Platz frei wird.';

  @override
  String get calendarReminderAppOnlyMessage =>
      'Lass Axichat geöffnet, um auf diesem Gerät Erinnerungen zu erhalten.';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      'Für einige Erinnerungen ist noch kein Platz. Lass Axichat geöffnet, um Erinnerungen zu erhalten und weitere einzuplanen.';

  @override
  String get calendarReminderUnavailableMessage =>
      'Einige Erinnerungen konnten auf diesem Gerät nicht eingeplant werden. Öffne Axichat erneut, um es noch einmal zu versuchen.';

  @override
  String get calendarReminderBeforeStartLabel => 'Vor Beginn';

  @override
  String get calendarReminderBeforeDeadlineLabel => 'Vor Frist';

  @override
  String get calendarReminderAtStartLabel => 'Bei Beginn';

  @override
  String get calendarReminderAtDeadlineLabel => 'Zur Frist';

  @override
  String get calendarReminderAdvancedAlarms => 'Erweiterte Alarme';

  @override
  String get calendarReminderAdvancedAlarmsActive => 'Aktiv';

  @override
  String get calendarReminderAdvancedAlarmsApplied =>
      'Erweiterte Alarme angewendet';

  @override
  String get calendarReminderNotificationsRequiredTitle =>
      'Erinnerungen benötigen Benachrichtigungen';

  @override
  String get calendarReminderNotificationsRequiredMessage =>
      'Aktiviere Benachrichtigungen, um auf diesem Gerät Erinnerungen hinzuzufügen.';

  @override
  String get calendarReminderOpenSettings => 'Einstellungen öffnen';

  @override
  String get calendarReminderMixedLabel => 'Gemischt';

  @override
  String get calendarLinkGeoSectionTitle => 'Link & Geo';

  @override
  String get calendarLinkHint => 'Link';

  @override
  String get calendarLatitudeHint => 'Breitengrad';

  @override
  String get calendarLongitudeHint => 'Längengrad';

  @override
  String get calendarAvailabilityCardShareLabel => 'Verfügbarkeit';

  @override
  String get calendarAvailabilityCardShareSubtitle =>
      'Tippen, um Frei/Belegt anzuzeigen.';

  @override
  String get calendarAvailabilityViewerSourceLabel => 'Vergleichen mit';

  @override
  String get calendarAvailabilityViewerPersonalLabel => 'Persönlicher Kalender';

  @override
  String get calendarAvailabilityViewerChatLabel => 'Chat-Kalender';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return 'Chat-Kalender: $label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint =>
      'Auf gemeinsame Zeit tippen, um anzufragen.';

  @override
  String get calendarAvailabilityViewerTitleFallback => 'Frei/Belegt';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return 'Frei/Belegt für $owner';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return 'Belegt: $owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => 'Gemeinsam';

  @override
  String commonDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochen',
      one: '$count Woche',
    );
    return '$_temp0';
  }

  @override
  String commonDurationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '$count Tag',
    );
    return '$_temp0';
  }

  @override
  String get calendarCategoriesSectionTitle => 'Kategorien';

  @override
  String get calendarCategoriesHint => 'Kategorie hinzufügen';

  @override
  String get calendarAttachmentsTitle => 'Anhänge';

  @override
  String get calendarChecklistTitle => 'Checkliste';

  @override
  String get calendarParticipantRoleChair => 'Vorsitz';

  @override
  String get calendarParticipantRoleRequired => 'Erforderlich';

  @override
  String get calendarParticipantRoleOptional => 'Optional';

  @override
  String get calendarParticipantRoleNonParticipant => 'Nicht teilnehmend';

  @override
  String get calendarParticipantStatusNeedsAction => 'Aktion erforderlich';

  @override
  String get calendarParticipantStatusAccepted => 'Angenommen';

  @override
  String get calendarParticipantStatusDeclined => 'Abgelehnt';

  @override
  String get calendarParticipantStatusTentative => 'Vorläufig';

  @override
  String get calendarParticipantStatusDelegated => 'Delegiert';

  @override
  String get calendarParticipantStatusCompleted => 'Abgeschlossen';

  @override
  String get calendarParticipantStatusInProcess => 'In Bearbeitung';

  @override
  String get calendarInvitationStatusTitle => 'Einladungsstatus';

  @override
  String get calendarInvitationMethodLabel => 'Methode';

  @override
  String get calendarInvitationSequenceLabel => 'Sequenz';

  @override
  String get calendarInvitationRequestStatusLabel => 'Anfragestatus';

  @override
  String get meetingRequestsTitle => 'Besprechungseinladungen';

  @override
  String get meetingRequestsEmpty => 'Keine Besprechungseinladungen';

  @override
  String get meetingsTitle => 'Besprechungen';

  @override
  String get meetingsEmpty => 'Noch keine Besprechungen';

  @override
  String get meetingsNewAction => 'Neue Besprechung';

  @override
  String get meetingsRequestsTab => 'Anfragen';

  @override
  String get meetingsUpcomingTab => 'Bevorstehend';

  @override
  String get meetingsHistoryTab => 'Verlauf';

  @override
  String get meetingsUpcomingEmpty => 'Keine bevorstehenden Besprechungen';

  @override
  String get meetingsHistoryEmpty => 'Kein Besprechungsverlauf';

  @override
  String get meetingBasicsLabel => 'Grundlagen';

  @override
  String get meetingGuestsLabel => 'Gäste';

  @override
  String get meetingAccountRequired => 'Wähle ein E-Mail-Konto aus.';

  @override
  String get meetingGuestsRequired => 'Füge mindestens einen Gast hinzu.';

  @override
  String get meetingTimeZoneInvalid => 'Gib eine gültige Zeitzone ein.';

  @override
  String get meetingDateRangeInvalid => 'Das Ende muss nach dem Beginn liegen.';

  @override
  String get meetingRemovedRecipientsHelp =>
      'Diese Gäste erhalten eine Absage, wenn du diese Aktualisierung sendest.';

  @override
  String get meetingPeopleLabel => 'Personen';

  @override
  String get meetingGuestRoleRequired =>
      'Wähle unter „Gastrollen“ für jeden Gast „Erforderlich“ oder „Optional“.';

  @override
  String get meetingGuestRolesLabel => 'Gastrollen';

  @override
  String get meetingGuestAddressHint => 'Beliebige E-Mail-Adresse hinzufügen';

  @override
  String get meetingRequestResponsesLabel => 'Gäste um Antwort bitten';

  @override
  String get meetingTitleHint => 'Besprechungstitel';

  @override
  String get meetingUntitledTitle => 'Unbenannte Besprechung';

  @override
  String get meetingAccountUnavailable =>
      'Das E-Mail-Konto dieser Besprechung ist nicht verfügbar.';

  @override
  String get meetingAllDayLabel => 'Ganztägig';

  @override
  String get calendarTimeZoneSetting => 'Kalenderzeitzone';

  @override
  String get calendarUseDeviceTimeZone => 'Gerätezeitzone verwenden';

  @override
  String get calendarTimeZoneInvalidSlot =>
      'Diese Uhrzeit existiert in der ausgewählten Zeitzone nicht.';

  @override
  String get meetingTimeZoneLabel => 'Zeitzone';

  @override
  String get meetingTimeZoneSearchHint => 'Stadt oder Zeitzone suchen';

  @override
  String get meetingLocationMissing => 'Kein Ort angegeben';

  @override
  String get meetingOpenLink => 'Besprechungslink öffnen';

  @override
  String get meetingLocationFieldLabel => 'Ort';

  @override
  String get meetingUrlFieldLabel => 'Besprechungslink';

  @override
  String get meetingDescriptionFieldLabel => 'Beschreibung';

  @override
  String get meetingTypeTask => 'Aufgabe';

  @override
  String get meetingTypeMeeting => 'Besprechung';

  @override
  String get meetingConvertAction => 'Besprechung aus diesem Eintrag erstellen';

  @override
  String get meetingScheduleAgain => 'Erneut planen';

  @override
  String get meetingScheduleAgainInvalid =>
      'Diese Uhrzeit ist an diesem Datum nicht verfügbar. Wähle ein anderes Datum.';

  @override
  String get meetingEditAction => 'Besprechung bearbeiten';

  @override
  String get meetingRelayWarning =>
      'Die E-Mail wurde von einem anderen Absender weitergeleitet. Die RSVP-Identität stammt aus der Kalenderantwort.';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return 'Meeting-Aktionen für $mailbox sind auf diesem Gerät nicht verfügbar.';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address hat zugesagt';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address nimmt vielleicht teil';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address hat abgesagt';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return 'Organisator: $address';
  }

  @override
  String meetingLocationLabel(String location) {
    return 'Ort: $location';
  }

  @override
  String get meetingAcceptAction => 'Annehmen';

  @override
  String get meetingRespondAction => 'Antwort senden';

  @override
  String get meetingTentativeAction => 'Vielleicht';

  @override
  String get meetingDeclineAction => 'Ablehnen';

  @override
  String get meetingStatusDraft => 'Entwurf';

  @override
  String get meetingStatusScheduled => 'Geplant';

  @override
  String get meetingStatusPast => 'Vergangen';

  @override
  String get meetingStatusNeedsAction => 'Antwort erforderlich';

  @override
  String get meetingStatusAccepted => 'Angenommen';

  @override
  String get meetingStatusTentative => 'Vorläufig';

  @override
  String get meetingStatusDeclined => 'Abgelehnt';

  @override
  String get meetingStatusCancelled => 'Abgesagt';

  @override
  String get meetingStatusInvalid => 'Ungültige Einladung';

  @override
  String meetingResponseSubject(String title) {
    return 'AW: $title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return 'Angenommen: $title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return 'Vorläufig angenommen: $title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return 'Abgelehnt: $title';
  }

  @override
  String get meetingSendFailed =>
      'Einige Besprechungs-E-Mails konnten nicht gesendet werden. Prüfe die Empfänger und versuche es erneut.';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return 'Der Betreff der Besprechungs-E-Mail darf höchstens $max $unit lang sein. Kürze den Besprechungstitel und versuche es erneut.';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return 'Die Besprechungseinladung ist zu groß (höchstens $max $unit). Kürze die Angaben und versuche es erneut.';
  }

  @override
  String get meetingInvitationUnsupported =>
      'Diese Einladung kann nicht sicher verarbeitet werden.';

  @override
  String get meetingUnavailable =>
      'Diese Besprechung ist nicht mehr verfügbar.';

  @override
  String get meetingViewOriginalEmail => 'Original-E-Mail anzeigen';

  @override
  String get meetingOriginalEmailTitle => 'Original-E-Mail';

  @override
  String get meetingViewInChat => 'Im Chat anzeigen';

  @override
  String get meetingSourceUnavailable =>
      'Die ursprüngliche Besprechungsnachricht ist nicht verfügbar.';

  @override
  String get meetingEmailAwaitingSend =>
      'Warten auf die E-Mail-Versandbestätigung.';

  @override
  String get meetingInvitationsUseEmail =>
      'Einladungen werden per E-Mail gesendet.';

  @override
  String get meetingSendInvitationAction => 'Einladung senden';

  @override
  String meetingRequestSubject(String title) {
    return 'Einladung: $title';
  }

  @override
  String get meetingRequestComposerSubtitle =>
      'Eine Besprechungsanfrage per E-Mail senden.';

  @override
  String get meetingEmailActionSubtitle =>
      'Absage-E-Mails werden an die ausgewählten Gäste gesendet.';

  @override
  String get meetingEmailMessageLabel => 'E-Mail-Nachricht';

  @override
  String get meetingRemovedRecipientsLabel => 'Entfernte Teilnehmer';

  @override
  String get meetingRequestSent => 'Besprechungs-E-Mail zum Versand übergeben.';

  @override
  String get meetingDetailsTitle => 'Besprechungsdetails';

  @override
  String meetingAttendeesLabel(String addresses) {
    return 'Teilnehmer: $addresses';
  }

  @override
  String get meetingSendUpdateAction => 'Aktualisierung senden';

  @override
  String get meetingCancelAction => 'Besprechung absagen';

  @override
  String meetingUpdateSubject(String title) {
    return 'Aktualisiert: $title';
  }

  @override
  String meetingUpdateBody(String title) {
    return 'Besprechung aktualisiert: $title';
  }

  @override
  String get meetingRescheduleTitle => 'Besprechung neu planen?';

  @override
  String meetingRescheduleMessage(String title) {
    return 'Dadurch wird $title aktualisiert und jeder unten angezeigte Gast per E-Mail benachrichtigt.';
  }

  @override
  String get meetingRescheduleCurrentTime => 'Aktuelle Zeit';

  @override
  String get meetingRescheduleNewTime => 'Neue Zeit';

  @override
  String get meetingRescheduleAction => 'Neu planen';

  @override
  String meetingCancelSubject(String title) {
    return 'Abgesagt: $title';
  }

  @override
  String meetingCancelBody(String title) {
    return 'Besprechung abgesagt: $title';
  }

  @override
  String get meetingScheduleRequired =>
      'Planen Sie den Eintrag, bevor Sie eine Besprechungseinladung senden.';

  @override
  String get calendarMethodPublish => 'Veröffentlichen';

  @override
  String get calendarMethodRequest => 'Anfrage';

  @override
  String get calendarMethodReply => 'Antwort';

  @override
  String get calendarMethodCancel => 'Abbrechen';

  @override
  String get calendarMethodAdd => 'Hinzufügen';

  @override
  String get calendarMethodRefresh => 'Aktualisieren';

  @override
  String get calendarMethodCounter => 'Gegenvorschlag';

  @override
  String get calendarMethodDeclineCounter => 'Gegenvorschlag ablehnen';

  @override
  String get calendarIcsDiagnosticsTitle => 'ICS-Diagnose';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => 'Metadaten';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle => 'Roh-Eigenschaften';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle => 'Roh-Komponenten';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => 'Nicht gesetzt';

  @override
  String get calendarIcsDiagnosticsParametersLabel => 'Parameter';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => 'Eigenschaften';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => 'Unterkomponenten';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => 'Eigenschaft';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => 'Komponente';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => 'Parameter';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Eigenschaften',
      one: '$count Eigenschaft',
    );
    return '$_temp0';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Unterkomponenten',
      one: '$count Unterkomponente',
    );
    return '$_temp0';
  }

  @override
  String get calendarRecurrenceFrequencyNever => 'Nie';

  @override
  String get calendarRecurrenceFrequencyDaily => 'Täglich';

  @override
  String get calendarRecurrenceFrequencyWeekdays => 'Wochentage';

  @override
  String get calendarRecurrenceFrequencyWeekly => 'Wöchentlich';

  @override
  String get calendarRecurrenceFrequencyMonthly => 'Monatlich';

  @override
  String get calendarRecurrenceFrequencyYearly => 'Jährlich';

  @override
  String get calendarRecurrenceIntervalDays => 'Tag(e)';

  @override
  String get calendarRecurrenceIntervalWeeks => 'Woche(n)';

  @override
  String get calendarRecurrenceIntervalMonths => 'Monat(e)';

  @override
  String get calendarRecurrenceIntervalYears => 'Jahr(e)';

  @override
  String get calendarRecurrenceIntervalTimes => 'Mal';

  @override
  String get calendarRecurrenceRepeatEveryLabel => 'Wiederholen alle';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => 'Erweiterte Regeln';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel =>
      'Erweiterte Regeln angewendet';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => 'Aktiv';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => 'Wochentagsregeln';

  @override
  String get calendarRecurrenceWeekdayRulesHelper =>
      'Füge Regeln wie jeden Montag oder 1. Freitag hinzu.';

  @override
  String get calendarRecurrenceMonthsLabel => 'Monate';

  @override
  String get calendarRecurrenceMonthDaysLabel => 'Monatstage';

  @override
  String get calendarRecurrenceMonthDaysHint => 'z. B. 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => 'Jahrestage';

  @override
  String get calendarRecurrenceYearDaysHint => 'z. B. 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => 'Wochennummern';

  @override
  String get calendarRecurrenceWeekNumbersHint => 'z. B. 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => 'Positionen';

  @override
  String get calendarRecurrenceSetPositionsHint => 'z. B. 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => 'Zusätzliche Daten';

  @override
  String get calendarRecurrenceAdditionalDatesHint =>
      'Datum zum Hinzufügen wählen';

  @override
  String get calendarRecurrenceExcludedDatesLabel => 'Ausgeschlossene Daten';

  @override
  String get calendarRecurrenceExcludedDatesHint =>
      'Datum zum Ausschließen wählen';

  @override
  String get calendarRecurrenceTimeFiltersLabel => 'Zeitfilter';

  @override
  String get calendarRecurrenceHoursLabel => 'Stunden';

  @override
  String get calendarRecurrenceMinutesLabel => 'Minuten';

  @override
  String get calendarRecurrenceSecondsLabel => 'Sekunden';

  @override
  String get calendarRecurrenceEndHeaderLabel => 'Ende';

  @override
  String get calendarRecurrenceEndModeNever => 'Nie';

  @override
  String get calendarRecurrenceEndModeUntil => 'Am Datum';

  @override
  String get calendarRecurrenceEndModeCount => 'Nach N Vorkommen';

  @override
  String get calendarRecurrenceOccurrences => 'Wiederholungen';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '≈ $count Wiederholungen';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return 'Endet am $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => 'Jede/r';

  @override
  String get calendarRecurrenceOrdinalFirst => '1.';

  @override
  String get calendarRecurrenceOrdinalSecond => '2.';

  @override
  String get calendarRecurrenceOrdinalThird => '3.';

  @override
  String get calendarRecurrenceOrdinalFourth => '4.';

  @override
  String get calendarRecurrenceOrdinalFifth => '5.';

  @override
  String get calendarRecurrenceOrdinalLast => 'Letzte/r';

  @override
  String get calendarRecurrenceOrdinalSecondLast => '2. letzte/r';

  @override
  String get calendarRecurrenceOrdinalThirdLast => '3. letzte/r';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '4. letzte/r';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '5. letzte/r';

  @override
  String get serviceAdvisoryIncidentTitle => 'axi.im-Dienststörung';

  @override
  String get serviceAdvisoryMaintenanceTitle => 'Geplante axi.im-Wartung';

  @override
  String get serviceAdvisoryIncidentLabel => 'Dienststörung';

  @override
  String get serviceAdvisoryMaintenanceLabel => 'Geplante Wartung';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return 'Geplant für $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return 'Aktiv bis $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return 'Aktiv seit $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return 'Aktualisiert $time';
  }

  @override
  String get serviceAdvisoryViewStatus => 'Status anzeigen';

  @override
  String get serviceAdvisoryDismiss => 'Statushinweis schließen';

  @override
  String get linkedXmppAccountsTitle => 'Verknüpfte XMPP-Konten';

  @override
  String get linkedXmppAccountsDescription =>
      'Sende und empfange Direktnachrichten über deine anderen XMPP-Konten.';

  @override
  String get linkedXmppAccountsReplyNotice =>
      'Wenn du ein anderes Konto wählst, öffnet sich dessen separater Chat mit diesem Kontakt. Dieser Chat behält sein ursprüngliches Konto und seinen Verlauf.';

  @override
  String get linkedXmppAccountsDeviceNotice =>
      'Verbinde jedes Konto auf jedem verwendeten Gerät separat.';

  @override
  String get linkedXmppLoadOlderConversations => 'Ältere Unterhaltungen laden';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      'Enthält ältere Direktnachrichten, die du gesendet und empfangen hast. Dateianhänge werden nicht heruntergeladen.';

  @override
  String get linkedXmppOlderConversationsExhausted =>
      'Der gesamte verfügbare Verlauf des verknüpften Kontos wurde geladen.';

  @override
  String get linkedXmppAccountsEmpty => 'Keine verknüpften XMPP-Konten.';

  @override
  String get linkedXmppAddAccount => 'XMPP-Konto verknüpfen';

  @override
  String get linkedXmppEditAccount => 'Einstellungen des verknüpften Kontos';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint =>
      'Passwort (leer lassen, um das aktuelle beizubehalten)';

  @override
  String get linkedXmppRememberPasswordLabel =>
      'Dieses Passwort auf diesem Gerät speichern';

  @override
  String get linkedXmppRememberPasswordDescription =>
      'Wenn dies deaktiviert ist, gib das Passwort nach dem Abmelden oder einem Neustart von Axichat erneut ein.';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      'Dein Hauptkonto wird nicht gespeichert. Deshalb wird dieses Passwort nur bis zur Abmeldung oder zum Neustart von Axichat aufbewahrt.';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat konnte ein verknüpftes XMPP-Passwort nicht sicher lesen, speichern oder entfernen. Prüfe den sicheren Speicher dieses Geräts, bevor du fortfährst.';

  @override
  String get linkedXmppAdvancedOptions => 'Erweiterte Serveroptionen';

  @override
  String get linkedXmppHostPlaceholder => 'XMPP-Host (optional)';

  @override
  String get linkedXmppEndpointSecurityLabel => 'Verbindungssicherheit';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => 'Direktes TLS';

  @override
  String get linkedXmppDiscoveryDescription =>
      'Lass die Serverfelder leer, um die DNS-Einstellungen der Kontodomäne zu verwenden.';

  @override
  String get mucRoomBookmarkPending =>
      'Raumlesezeichen wartet auf Synchronisierung';

  @override
  String get draftSyncProtectedContent =>
      'Zum Schutz der Unterhaltung auf diesem Gerät gespeichert';

  @override
  String get contactsSortAlphabetical => 'Alphabetisch';

  @override
  String get contactsSortRecentlyAdded => 'Kürzlich hinzugefügt';

  @override
  String get contactsSortRecentlyMessaged => 'Kürzlich geschrieben';

  @override
  String get contactsSaveDestination => 'Speichern in';

  @override
  String get rosterRejectionUnconfirmed =>
      'Die Ablehnung konnte nicht bestätigt werden. Versuche es erneut.';

  @override
  String get contactsChooseRoster => 'Kontaktliste auswählen';

  @override
  String get contactsRoomNotAllowed =>
      'Gruppenchats können nicht als Kontakte hinzugefügt werden.';

  @override
  String contactsRosterNameMismatch(String name) {
    return 'Der Server hat „$name“ gespeichert. Wähle „Weiter“, um diesen Namen zu behalten und den Onlinestatus anzufragen.';
  }

  @override
  String get contactsRosterNameMissing =>
      'Der Server hat den Kontakt ohne Namen gespeichert. Wähle „Weiter“, um den Onlinestatus anzufragen.';

  @override
  String get contactsRosterAddIncomplete =>
      'Kontakt gespeichert. Versuche erneut, den Onlinestatus anzufragen.';

  @override
  String contactsAlreadyInRoster(String account) {
    return 'Bereits in der XMPP-Kontaktliste für $account.';
  }

  @override
  String get linkedXmppEnableAccount => 'Aktivieren';

  @override
  String get linkedXmppDisableAccount => 'Konto deaktivieren';

  @override
  String get linkedXmppStatusDisabled => 'Deaktiviert';

  @override
  String get linkedXmppStatusPaused => 'Im Hintergrund pausiert';

  @override
  String get linkedXmppStatusNeedsPassword => 'Passwort erforderlich';

  @override
  String get linkedXmppStatusEncryptionUnavailable =>
      'Verbunden; OMEMO nicht verfügbar';

  @override
  String get linkedAccountCheckInternet =>
      'Prüfe deine Internetverbindung und versuche es erneut.';

  @override
  String get linkedAccountReconnectPassword =>
      'Gib dein Passwort ein, um die Verbindung wiederherzustellen.';

  @override
  String get linkedXmppStatusConnectionFailed => 'Verbindung fehlgeschlagen';

  @override
  String get linkedXmppMamUnsupportedError =>
      'Der Archivimport ist nicht verfügbar, weil der Server dieses Kontos keine XMPP-Nachrichtenarchive (XEP-0313) unterstützt.';

  @override
  String get linkedXmppRemoveTitle => 'Verknüpftes Konto entfernen?';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat stellt keine Verbindung mehr zu $account her. Importierte Nachrichten bleiben im Verlauf erhalten.';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      'Das Konto wurde aus Axichat entfernt, aber sein OMEMO-Gerät konnte nicht vom externen Server entfernt werden. Axichat verwendet dieses Gerät erneut, wenn du das Konto wieder verknüpfst, und versucht beim nächsten Entfernen erneut, es zu entfernen.';

  @override
  String get linkedXmppPrincipalAccountError =>
      'Verknüpfe ein anderes Konto als dein Axichat-Hauptkonto.';

  @override
  String get linkedAxiImAccountError =>
      'Du kannst kein @axi.im-Konto verknüpfen.';

  @override
  String get linkedXmppPortError => 'Gib einen Port zwischen 1 und 65535 ein.';

  @override
  String get linkedXmppServerFieldsError =>
      'Gib sowohl einen XMPP-Host als auch einen Port ein oder lass beide Felder leer.';

  @override
  String get chatEncryptionTitle => 'Nachrichtenverschlüsselung';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => 'Klartext';

  @override
  String get chatPlaintextConfirmation =>
      'Neue Nachrichten in diesem Chat werden ohne Ende-zu-Ende-Verschlüsselung gesendet.';

  @override
  String get chatEncryptionDescription =>
      'OMEMO verschlüsselt Nachrichteninhalte und Dateien, aber neue Geräte können ältere archivierte Nachrichten möglicherweise nicht entschlüsseln. Reaktionen und Einladungen setzen kompatible Geräte voraus. Server können weiterhin Tippanzeigen, Zustell- und Lesebestätigungen sowie Routing-Metadaten sehen.';

  @override
  String get chatEncryptionEnableAction => 'Nachrichten verschlüsseln';

  @override
  String get chatEncryptionDisableAction => 'Verschlüsselung ausschalten';

  @override
  String get chatEncryptionLearnMore => 'Mehr erfahren';

  @override
  String get chatEncryptionShowLess => 'Weniger anzeigen';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      'Diese Nachricht wurde für andere Geräte verschlüsselt. Bei älteren Nachrichten ist das normal, wenn du dich auf einem neuen Gerät anmeldest. Ein Gerät, das sie empfangen hat, kann sie möglicherweise noch anzeigen. Eine Reparatur oder das Ausschalten der Verschlüsselung kann diese Nachricht nicht entschlüsseln.';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      'Dieses Gerät hat nicht den Schlüssel, der zum Lesen dieser Nachricht benötigt wird. Eine Reparatur kann diesen Schlüssel nicht wiederherstellen. Ein anderes Gerät, das die Nachricht empfangen hat, besitzt möglicherweise noch eine lesbare Kopie.';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      'Dieses Gerät hat nicht die Verschlüsselungssitzung, die zum Lesen dieser Nachricht benötigt wird. Das kann nach einer Neuinstallation oder dem Zurücksetzen der Verschlüsselung passieren. Ein anderes Gerät, das die Nachricht empfangen hat, besitzt möglicherweise noch eine lesbare Kopie.';

  @override
  String get chatEncryptionRepairExplanation =>
      'Die Verschlüsselungssitzung mit dem sendenden Gerät konnte diese Nachricht nicht verarbeiten. Eine Reparatur richtet eine neue Sitzung für künftige Nachrichten ein; sie garantiert keine Wiederherstellung dieser Nachricht. Der Absender muss sie möglicherweise erneut senden.';

  @override
  String get chatEncryptionRecipientExplanation =>
      'Für diesen Kontakt sind keine kompatiblen Verschlüsselungsgeräte verfügbar. Der Kontakt muss möglicherweise einen Client öffnen, der älteres OMEMO unterstützt. Versuche es erneut, sobald die Geräte verfügbar sind. Das Ausschalten der Verschlüsselung gilt für künftige Sendevorgänge; diese Nachricht wird dadurch nicht erneut gesendet.';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat konnte keine verwendbaren Verschlüsselungsschlüssel für die Geräte dieses Kontakts abrufen. Dessen Client oder Server ist möglicherweise vorübergehend nicht erreichbar. Versuche es nach dem erneuten Verbinden oder nachdem der Kontakt seinen Client geöffnet hat noch einmal.';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat konnte die Verschlüsselungsschlüssel dieses Geräts nicht auf deinem Server veröffentlichen. Kontakte benötigen sie, um dir verschlüsselte Nachrichten zu senden. Verbinde dich erneut und versuche es noch einmal.';

  @override
  String get chatComposerEncryptedMessageHint =>
      'Verschlüsselte Nachricht senden';

  @override
  String get chatComposerPlaintextMessageHint => 'Klartextnachricht senden';

  @override
  String chatReceivedThroughLabel(String address) {
    return 'Empfangen über $address';
  }

  @override
  String chatSendingFromLabel(String address) {
    return 'Senden von $address';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => 'Empfangen über';

  @override
  String get chatMessageDetailsSendingFromLabel => 'Gesendet von';

  @override
  String get chatsAllAccounts => 'Alle Konten';

  @override
  String get chatsFilterAccounts => 'Nach Konto filtern';

  @override
  String chatsAccountLabel(String address) {
    return 'Konto: $address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      'Verbinde dieses Postfach in den Einstellungen erneut, um darüber zu senden, oder fahre mit deinem Hauptkonto fort.';

  @override
  String get chatExternalMailboxUnavailable =>
      'Dieses Postfach ist auf diesem Gerät nicht verfügbar. Du kannst mit deinem Hauptkonto fortfahren.';

  @override
  String get chatLinkedContinueFailed =>
      'Der Chat des Hauptkontos konnte nicht geöffnet werden. Deine Nachricht bleibt hier erhalten. Versuche es erneut.';

  @override
  String chatLinkedContinueAs(String address) {
    return 'Weiter als $address';
  }

  @override
  String get chatLinkedContinueDescription =>
      'Öffne den separaten Chat des Hauptkontos mit diesem Kontakt. Dieser Chat behält sein ursprüngliches Konto und seinen Verlauf.';

  @override
  String get chatLinkedRelatedHistory => 'Verlauf verknüpfter Konten';

  @override
  String get chatLinkedViewHistory => 'Unterhaltung anzeigen';

  @override
  String get chatHistoryImage => 'Bild';

  @override
  String get chatHistoryVideo => 'Video';

  @override
  String get chatHistoryFile => 'Datei';

  @override
  String chatLinkedUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ungelesene verknüpfte Nachrichten',
      one: '1 ungelesene verknüpfte Nachricht',
    );
    return '$_temp0';
  }

  @override
  String get omemoFallbackBody =>
      'Ich habe dir eine OMEMO-verschlüsselte Nachricht gesendet, aber dein Client unterstützt sie nicht.';

  @override
  String get commonWorking => 'Wird bearbeitet';

  @override
  String get composerPendingRecipientRequired =>
      'Füge den ausstehenden Empfänger hinzu oder lösche die Eingabe, bevor du fortfährst.';

  @override
  String get chatsUnreadOnly => 'Nur ungelesene';

  @override
  String get chatsUnreadFilteredEmpty =>
      'Keine ungelesenen Unterhaltungen entsprechen diesen Filtern';

  @override
  String get focusRegionNavigation => 'Navigation';

  @override
  String get focusRegionList => 'Aktive Liste';

  @override
  String get focusRegionComposer => 'Nachricht verfassen';

  @override
  String get calendarMonthViewAllEvents => 'Alle Ereignisse anzeigen';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date: $eventCount Ereignisse, $meetingCount Besprechungen';
  }

  @override
  String get chatHistoryFirstUnread => 'Erste ungelesene Nachricht';

  @override
  String get chatHistoryLatest => 'Neueste';

  @override
  String get chatHistoryLoadOlder => 'Ältere Nachrichten laden';

  @override
  String get chatHistoryWrite => 'Nachricht schreiben';

  @override
  String get chatHistoryEnterMessage => 'Nachricht lesen';

  @override
  String get chatHistoryReturnToMessage => 'Zur Nachricht zurückkehren';

  @override
  String get chatHistoryTargetUnavailable =>
      'Diese Nachricht ist nicht mehr verfügbar.';

  @override
  String contactsRequestsAction(int count) {
    return 'XMPP-Kontakteinladungen ($count)';
  }

  @override
  String get contactsRequestsTitle => 'XMPP-Kontakteinladungen';

  @override
  String get rosterAcceptRequest => 'Annehmen';

  @override
  String get rosterRejectRequest => 'Ablehnen';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return 'Kontaktanfrage von $jid annehmen';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return 'Kontaktanfrage von $jid ablehnen';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return 'Aufgabe: $title, $date, $timeRange, $status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return 'Besprechung: $title, $date, $timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return 'Ganztägiger Termin: $title, $date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return 'Ganztägige Besprechung: $title, $date';
  }

  @override
  String get commonPlay => 'Abspielen';

  @override
  String get commonPause => 'Pause';

  @override
  String get authShowPassword => 'Passwort anzeigen';

  @override
  String get authHidePassword => 'Passwort verbergen';

  @override
  String get debugDeleteStoredCredentials =>
      'Gespeicherte Zugangsdaten löschen';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return 'Aus $name entfernen';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab und Umschalt+Tab wechseln zwischen Steuerelementen. F6 und Umschalt+F6 wechseln zwischen App-Bereichen.';

  @override
  String get keyboardHelpCollections =>
      'Verwende Pfeiltasten und Pos1/Ende in Listen und Menüs. Tab verlässt die Liste. Eingabe oder Leertaste aktiviert eine Aktion.';

  @override
  String get keyboardHelpReading =>
      'Im Nachrichtenverlauf öffnet Eingabe den Inhalt einer Nachricht. Escape oder Zurück zur Nachricht führt zur Zusammenfassung. Textfelder behalten ihre üblichen Bearbeitungstasten.';

  @override
  String get keyboardHelpSurfaces =>
      'Escape schließt das innerste Menü oder Dialogfeld und kehrt zum auslösenden Element zurück. Zurück und Schließen sind ebenfalls verfügbar.';

  @override
  String get keyboardHelpRecipients =>
      'Übernimm einen Empfänger mit Eingabe, einem Vorschlag oder Hinzufügen. Tab fügt keinen hinzu. Bestätige oder lösche ausstehenden Empfängertext vor dem Senden.';

  @override
  String get emailHtmlPreparing => 'Nachricht wird vorbereitet…';

  @override
  String get emailHtmlPreparationFailed =>
      'Die Nachricht konnte nicht vorbereitet werden. Versuche es erneut.';

  @override
  String get emailHtmlBudgetExceeded =>
      'Diese Nachricht ist zu groß oder komplex, um vollständig angezeigt zu werden.';

  @override
  String get emailHtmlRowHeader => 'Zeilenüberschrift';

  @override
  String get recoveryCopySecret => 'Authentifikator-Geheimnis kopieren';

  @override
  String get recoveryCopySetupUri =>
      'Einrichtungslink für den Authentifikator kopieren';

  @override
  String get avatarCropLeftLabel => 'Linke Position (Pixel)';

  @override
  String get avatarCropTopLabel => 'Obere Position (Pixel)';

  @override
  String get avatarCropSideLabel => 'Quadratgröße (Pixel)';

  @override
  String get avatarCropApply => 'Zuschnitt anwenden';

  @override
  String get avatarCropReset => 'Zuschnitt zentrieren';

  @override
  String get avatarCropInvalid =>
      'Gib einen quadratischen Zuschnitt innerhalb der Bildgrenzen ein.';

  @override
  String get attachmentPdfLoading => 'Dokument wird geladen…';

  @override
  String get attachmentPdfOpenFailed =>
      'Dieses Dokument konnte nicht geöffnet werden.';

  @override
  String get attachmentPdfPasswordRequired =>
      'Gib das Passwort für das Dokument ein.';

  @override
  String get attachmentPdfPasswordIncorrect =>
      'Das Passwort wurde nicht akzeptiert. Versuche es erneut.';

  @override
  String get attachmentPdfPasswordLabel => 'Dokumentpasswort';

  @override
  String get attachmentPdfUnlock => 'Dokument entsperren';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return 'Seite $page von $pageCount';
  }

  @override
  String get attachmentPdfPreviousPage => 'Vorherige Seite';

  @override
  String get attachmentPdfNextPage => 'Nächste Seite';

  @override
  String get attachmentPdfShowText => 'Seitentext lesen';

  @override
  String get attachmentPdfShowDocument => 'Dokument anzeigen';

  @override
  String get attachmentPdfPageLoading => 'Seitentext wird geladen…';

  @override
  String get attachmentPdfPageFailed =>
      'Der Text dieser Seite konnte nicht gelesen werden.';

  @override
  String get attachmentPdfImageOnly =>
      'Diese Seite enthält keinen extrahierbaren Text. Sie enthält möglicherweise ein Bild oder gescannten Text.';

  @override
  String get attachmentPdfEmpty => 'Dieses Dokument hat keine Seiten.';

  @override
  String get attachmentPdfPageLinks => 'Links auf dieser Seite';

  @override
  String attachmentPdfGoToPage(int page) {
    return 'Zu Seite $page';
  }

  @override
  String get attachmentPdfTextTruncated =>
      'Es wird nur der Anfang dieser Seite angezeigt.';

  @override
  String get attachmentDownloadVideo => 'Video herunterladen';

  @override
  String get attachmentPlayVideo => 'Video abspielen';

  @override
  String get attachmentPauseVideo => 'Video pausieren';

  @override
  String get avatarApplyColor => 'Farbe anwenden';

  @override
  String get avatarColorCodeLabel => 'Farbcode (AARRGGBB)';

  @override
  String get avatarColorCodeInvalid =>
      'Gib 8 Hexadezimalziffern ein: Alpha, Rot, Grün, Blau.';

  @override
  String get avatarColorPresetAccent => 'Akzent';

  @override
  String get avatarColorPresetPrimary => 'Primär';

  @override
  String get avatarColorPresetSecondary => 'Sekundär';

  @override
  String get avatarColorPresetCard => 'Karte';

  @override
  String get avatarColorPresetBackground => 'Hintergrund';

  @override
  String get avatarColorPresetForeground => 'Gedämpfter Vordergrund';

  @override
  String get accessibilityMoveUp => 'Nach oben verschieben';

  @override
  String get accessibilityMoveDown => 'Nach unten verschieben';

  @override
  String get accessibilityMoveFirst => 'An den Anfang verschieben';

  @override
  String get accessibilityMoveLast => 'An das Ende verschieben';

  @override
  String get calendarSidebarWidth => 'Seitenleistenbreite';

  @override
  String get calendarSidebarWidthNarrow => 'Schmal';

  @override
  String get calendarSidebarWidthDefault => 'Standard';

  @override
  String get calendarSidebarWidthWide => 'Breit';

  @override
  String get calendarDayEventEditSeries => 'Serie bearbeiten';

  @override
  String get calendarDayEventSeriesScope =>
      'Änderungen gelten für alle Termine dieser Serie.';

  @override
  String get calendarDayEventSaveSeries => 'Serie speichern';

  @override
  String get calendarDayEventDeleteSeries => 'Serie löschen';

  @override
  String get calendarOccurrenceScopeTitle => 'Zeitplanänderungen anwenden auf';

  @override
  String get calendarOccurrenceScopeInstance => 'Diesen Termin';

  @override
  String get calendarOccurrenceScopeFuture => 'Diesen und zukünftige Termine';

  @override
  String get calendarOccurrenceSeriesScope =>
      'Der Erledigungsstatus gilt für diesen Termin. Titel, Beschreibung, Ort, Priorität, Checkliste, Frist, Erinnerungen, Wiederholung und weitere Angaben gelten für die gesamte Serie.';

  @override
  String get calendarTaskUnavailable =>
      'Diese Aufgabe ist nicht mehr verfügbar. Schließe den Editor und wähle sie erneut aus.';

  @override
  String get calendarPasteTask => 'Aufgabe einfügen…';

  @override
  String get attachmentZoomIn => 'Vergrößern';

  @override
  String get attachmentZoomOut => 'Verkleinern';

  @override
  String get attachmentFitImage => 'Bild einpassen';

  @override
  String get attachmentEnterFullscreen => 'Vollbild öffnen';

  @override
  String get attachmentExitFullscreen => 'Vollbild verlassen';

  @override
  String get attachmentAlreadyZoomedIn => 'Maximal vergrößert';

  @override
  String get attachmentAlreadyZoomedOut => 'Minimal vergrößert';

  @override
  String get attachmentImageNavigationHint =>
      'Mit den Pfeiltasten verschieben.';

  @override
  String get backgroundMessagingWaitingForNetwork => 'Warten auf Netzwerk';

  @override
  String get backgroundMessagingPartiallyConnected =>
      'Einige Nachrichtenkonten sind nicht verbunden';

  @override
  String get backgroundMessagingActionRequired =>
      'Axichat öffnen, um Nachrichten wieder zu empfangen';

  @override
  String get backgroundMessagingReconnecting =>
      'Verbindung wird wiederhergestellt…';

  @override
  String chatsThruAccount(String address) {
    return 'Über: $address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return 'Verknüpft über: $address';
  }

  @override
  String get calendarQuickAddTitle => 'Schnell hinzufügen';

  @override
  String get calendarQuickAddMeeting => 'Besprechung schnell hinzufügen';

  @override
  String get profileConnectChatAccounts => 'Bestehende Chatkonten verbinden';

  @override
  String get profileConnectEmailAccounts =>
      'Bestehende E-Mail-Konten verbinden';

  @override
  String get calendarLinkFormatHint =>
      'Mit URL-Schema, zum Beispiel https://example.com.';

  @override
  String get calendarLatitudeFormatHint => 'Dezimalgrad, −90 bis 90.';

  @override
  String get calendarLongitudeFormatHint => 'Dezimalgrad, −180 bis 180.';

  @override
  String get calendarCoordinatesInvalid =>
      'Beide Koordinaten innerhalb der angegebenen Bereiche eingeben.';

  @override
  String get meetingTimedLabel => 'Mit Uhrzeit';

  @override
  String get meetingWhenLabel => 'Wann';

  @override
  String get meetingWhereLabel => 'Ort und Teilnahme';

  @override
  String get meetingLocalAccountLabel => 'Dein Konto';

  @override
  String get meetingAttendeesTitle => 'Teilnehmende';

  @override
  String get meetingYourResponseTitle => 'Auf Einladung antworten';

  @override
  String get meetingManageTitle => 'Besprechung verwalten';

  @override
  String get meetingInvitationStatusLabel => 'Einladungsstatus';

  @override
  String get meetingDisplayedTimeZoneLabel => 'Angezeigte Zeitzone';

  @override
  String get meetingInvitationTimeZoneLabel => 'Zeitzone der Einladung';

  @override
  String get meetingFloatingTimeLabel =>
      'Ortsunabhängige Uhrzeit (ohne Zeitzone)';

  @override
  String get meetingPrivateAttendanceHint =>
      'Deine Teilnahme ist privat. Es wird keine E-Mail gesendet.';

  @override
  String get meetingOrganizerNotNotified =>
      'Teilnahme gespeichert. Organisator nicht benachrichtigt.';

  @override
  String get meetingAttendanceSaveFailed =>
      'Deine Teilnahme konnte nicht gespeichert werden. Versuche es erneut.';

  @override
  String get meetingAttendanceTitle => 'Deine Teilnahme';

  @override
  String get meetingOrganizerTitle => 'Organisator';

  @override
  String get verificationAdvancedTitle => 'Erweiterte Verschlüsselung';

  @override
  String get verificationCompareDescription =>
      'Markiere ein Gerät nur dann als verifiziert, wenn sein Fingerabdruck mit dem übereinstimmt, den du persönlich oder über einen vertrauenswürdigen Kanal geprüft hast. Wenn du hier ein Gerät verifizierst, musst du neue Fingerabdrücke für diese Adresse auf dieser Installation freigeben.';

  @override
  String get verificationRefresh => 'Geräte aktualisieren';

  @override
  String get verificationOwnDevices => 'Deine Geräte';

  @override
  String get verificationContactDevices => 'Geräte des Kontakts';

  @override
  String get verificationInactiveDevices => 'Inaktive Geräte';

  @override
  String get verificationInactive => 'Inaktiv';

  @override
  String get verificationNeedsReview => 'Prüfung erforderlich';

  @override
  String get verificationAllowed => 'Zugelassen, nicht verifiziert';

  @override
  String get verificationBlocked => 'Blockiert';

  @override
  String get verificationCompromised => 'Kompromittiert';

  @override
  String get verificationMarkVerified => 'Als verifiziert markieren';

  @override
  String get verificationAllowUnverified => 'Ohne Verifizierung zulassen';

  @override
  String get verificationBlock => 'Gerät blockieren';

  @override
  String get verificationRepair => 'Verschlüsselung reparieren';

  @override
  String get verificationKeyUnavailable =>
      'Verschlüsselungsschlüssel nicht verfügbar. Aktualisiere die Geräte, um es erneut zu versuchen.';

  @override
  String get verificationReviewNotice =>
      'Neues Verschlüsselungsgerät muss geprüft werden';

  @override
  String get messageErrorOmemoSessionRepairRequired =>
      'Diese Nachricht konnte nicht entschlüsselt werden.';

  @override
  String get verificationRepairDescription =>
      'Die Reparatur stellt die Verschlüsselungssitzung dieses Geräts wieder her. Nachrichten, die nie für dieses Gerät verschlüsselt wurden, können nicht wiederhergestellt werden.';

  @override
  String get verificationRepairRequested => 'Reparatur angefordert';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider (nicht verfügbar)';
  }

  @override
  String get emailProviderOther => 'Andere / eigene Domain';

  @override
  String get linkedXmppCredentialsRejected =>
      'Anmeldung abgelehnt. Prüfe Kontoadresse und Passwort.';

  @override
  String get emailPresetMismatch =>
      'Wähle den Anbieter dieser Domain oder eine benutzerdefinierte Domain.';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain passt nicht zur Voreinstellung $provider. Ändere die Adresse oder den Anbieter.';
  }

  @override
  String get emailChooseProvider => 'E-Mail-Anbieter auswählen';

  @override
  String get emailProviderHelpLink => 'Einrichtung und Hilfe beim Anbieter';

  @override
  String get emailProviderGmailHelp =>
      'Verwende ein App-Passwort mit Bestätigung in zwei Schritten. Manche verwalteten Konten und Konten mit erweitertem Schutz erlauben keine App-Passwörter.';

  @override
  String get emailProviderFastmailHelp =>
      'Erstelle ein App-Passwort mit E-Mail-Zugriff. Der Basic-Tarif enthält keinen IMAP/SMTP-Zugriff.';

  @override
  String get emailProviderAppPasswordHelp =>
      'Erstelle in den Sicherheitseinstellungen des Anbieters ein Passwort für diese E-Mail-App. Aktiviere bei Bedarf IMAP. Kontobeschränkungen stehen in der Anleitung des Anbieters.';

  @override
  String get emailProviderEnableImapHelp =>
      'Aktiviere IMAP beim Anbieter und verwende bei Bedarf ein App-Passwort. Prüfe die regionalen Serverdaten in der Anleitung.';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP erfordert mail.com Premium und muss in den Postfacheinstellungen aktiviert werden. Verwende bei Bedarf ein App-Passwort.';

  @override
  String get emailProviderZohoHelp =>
      'Diese Vorgabe verwendet Zohos US-Server für Privatkonten. Verwende für Organisationskonten oder andere Regionen die manuellen Einstellungen mit den in Zoho Mail angezeigten Servernamen. Aktiviere IMAP und prüfe deinen Tarif.';

  @override
  String get emailProviderTelekomHelp =>
      'Verwende das separate Telekom-Passwort für E-Mail-Programme, nicht dein Web-Login-Passwort.';

  @override
  String get emailProviderPasswordHelp =>
      'Verwende die vom Anbieter angegebenen Zugangsdaten. Bei Zwei-Faktor-Authentifizierung kann ein App-Passwort nötig sein. Prüfe bei Alias-Adressen und eigenen Domains den Anmeldenamen.';

  @override
  String get emailProviderMicrosoftUnsupported =>
      'Direkte Verbindungen mit Outlook und Microsoft 365 werden noch nicht unterstützt. Du kannst eingehende E-Mails an deine axi.im-Adresse weiterleiten. Das ursprüngliche Postfach wird dabei nicht synchronisiert.';

  @override
  String get emailProviderOtherHelp =>
      'Nutze einen Anbieter mit passwortbasiertem IMAP und SMTP über TLS oder STARTTLS. Öffne die erweiterten Einstellungen und gib die Serverdaten des Anbieters ein. Automatische Erkennung ist nicht verfügbar.';

  @override
  String get emailSetupPreset => 'Anbietervorgabe';

  @override
  String get emailSetupManual => 'Manuelle Einstellungen';

  @override
  String get emailServerSettings => 'Servereinstellungen';

  @override
  String get emailIncomingServer => 'Posteingang (IMAP)';

  @override
  String get emailOutgoingServer => 'Postausgang (SMTP)';

  @override
  String get emailServerHost => 'Servername';

  @override
  String get emailServerPort => 'Port';

  @override
  String get emailServerUsername => 'Anmeldename';

  @override
  String get emailSameCredentials =>
      'Passwort des Posteingangs auch zum Senden verwenden';

  @override
  String get emailOutgoingPassword => 'Passwort für den Postausgang';

  @override
  String get emailAccountConfigured => 'Eingerichtet';

  @override
  String get emailAccountConnecting => 'Verbindung wird hergestellt';

  @override
  String get emailAccountOffline => 'Nicht verbunden';

  @override
  String get emailAccountError => 'Verbindungsfehler';

  @override
  String get emailSetupMissingOutgoingPassword =>
      'Gib das Passwort für ausgehende E-Mails in den erweiterten Einstellungen ein.';

  @override
  String get emailSetupInvalidSettings =>
      'Öffne die erweiterten Einstellungen und prüfe beide Servernamen, Ports, Verschlüsselungsarten und Anmeldenamen.';

  @override
  String get emailSetupNetworkError =>
      'Der Mailserver ist nicht erreichbar. Prüfe Verbindung und Servereinstellungen und versuche es erneut.';

  @override
  String get emailSetupTimeout =>
      'Zeitüberschreitung beim Verbindungsversuch. Prüfe deine Internetverbindung und die Servereinstellungen und versuche es erneut.';

  @override
  String get emailSetupCertificateError =>
      'Die sichere Verbindung konnte nicht überprüft werden. Prüfe Servername und Zertifikat beim Anbieter.';

  @override
  String get emailSetupStorageError =>
      'Kontoeinstellungen konnten nicht gespeichert werden. Prüfe den freien Speicherplatz und versuche es erneut.';

  @override
  String get emailInitializationError =>
      'Der E-Mail-Speicher auf diesem Gerät konnte nicht geöffnet werden. Starte Axichat neu und versuche es erneut.';

  @override
  String get emailSetupBusy =>
      'Ein anderer Kontovorgang läuft noch. Warte, bis er abgeschlossen ist.';

  @override
  String get emailSetupRecoveryRequired =>
      'Der Kontovorgang läuft noch. Das Ergebnis steht noch nicht fest. Warte vor einer weiteren Änderung. Falls das Problem bleibt, starte Axichat neu und prüfe die Kontoeinstellungen.';

  @override
  String get emailAdvancedSettings => 'Erweiterte Einstellungen';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return 'Keine Verbindung zu $provider für $address.';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return 'Verbindungsproblem mit $provider für $address.';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return 'Melde dich in den E-Mail-Kontoeinstellungen erneut bei $provider für $address an.';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider ($address): $message';
  }

  @override
  String get shareIntentTextTooLong =>
      'Der geteilte Text ist zu lang. Wähle weniger Text aus und teile ihn erneut.';

  @override
  String get shareIntentInvalidText =>
      'Der geteilte Text enthält nicht unterstützte Zeichen. Teile ihn erneut aus der ursprünglichen App.';

  @override
  String shareIntentTooManyAttachments(int count) {
    return 'Du kannst bis zu $count Anhänge auf einmal teilen. Wähle weniger Dateien aus und versuche es erneut.';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      'Ein oder mehrere geteilte Anhänge konnten nicht gelesen werden. Teile die Dateien erneut aus der ursprünglichen App.';

  @override
  String get shareIntentPreparationFailed =>
      'Der geteilte Inhalt konnte nicht geöffnet werden. Teile ihn erneut aus der ursprünglichen App.';

  @override
  String get designPreviewTitle => 'Designvorschau';

  @override
  String get designPreviewDescription =>
      'Vergleiche die verfeinerte Oberfläche mit dem aktuellen Design auf diesem Gerät.';

  @override
  String get designPreviewRefined => 'Verfeinerte Oberfläche';

  @override
  String get chatAddSubject => 'Betreff hinzufügen';

  @override
  String get chatHideSubject => 'Betreff ausblenden';

  @override
  String get recoverySendCodeAction => 'Wiederherstellungscode senden';

  @override
  String get recoveryVerifyCodeAction => 'Code bestätigen';

  @override
  String get recoveryResetPasswordAction => 'Passwort zurücksetzen';

  @override
  String get attachmentVideoBack => '10 Sekunden zurück';

  @override
  String get attachmentVideoForward => '10 Sekunden vor';

  @override
  String draftAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Anhänge',
      one: '1 Anhang',
    );
    return '$_temp0';
  }

  @override
  String get toastExpand => 'Hinweis erweitern';

  @override
  String get toastCollapse => 'Hinweis einklappen';

  @override
  String toastStackPosition(int position, int count) {
    return '$position von $count';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return 'Die Verschlüsselung wurde angehalten, weil ein Konto mehr als $limit Geräte auflistet. Die Person, der das Konto gehört, muss ungenutzte Geräte entfernen. Versuche es danach erneut.';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut =>
      'Die Einrichtung der Verschlüsselung hat zu lange gedauert. Versuche es erneut.';

  @override
  String get notificationsPermissionDescription =>
      'Erlaube Nachrichtenbenachrichtigungen auf diesem Gerät.';

  @override
  String get notificationsRestartAcknowledgement => 'Verstanden';

  @override
  String get meetingRequestResponsesDescription =>
      'Einladungen werden in beiden Fällen gesendet.';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      'Dies sind die Standardvorgaben für das Herunterladen von Anhängen. Einzelne Chats können davon abweichen.';

  @override
  String get attachmentCalendarShowSource =>
      'Kalender-Quelldaten anzeigen (.ics)';

  @override
  String get attachmentCalendarHideSource => 'Kalender-Quelldaten ausblenden';

  @override
  String get accountWebsitePlansAction => 'Tarife ansehen';

  @override
  String get accountWebsiteBillingAction =>
      'Abonnement auf der Website verwalten';

  @override
  String get settingsAllowOfflineAccess => 'Offline-Anmeldung erlauben';

  @override
  String get settingsAllowOfflineAccessDescription =>
      'Erlaube die Offline-Anmeldung nur auf Geräten, denen du vertraust.';

  @override
  String get settingsOfflineAccessRequiresRememberMe =>
      'Erfordert „Angemeldet bleiben“.';

  @override
  String get settingsOfflineAccessUnavailable =>
      'Die gespeicherte Anmeldung ist auf diesem Gerät nicht verfügbar.';

  @override
  String get chatsFavoriteAdded => 'Zu Favoriten hinzugefügt';

  @override
  String get chatsFavoriteRemoved => 'Aus Favoriten entfernt';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return 'Zeit der Einladung: $time ($zone)';
  }

  @override
  String get unknownSenderTitle => 'Unbekannter Absender';

  @override
  String get messageRequestsTitle => 'Unbekannte Absender';

  @override
  String get messageRequestsEmpty => 'Keine unbekannten Absender';

  @override
  String get messageRequestMoveToRequests =>
      'Zu unbekannten Absendern verschieben';

  @override
  String get messageRequestUpdateFailed =>
      'Diese Nachrichtenanfrage konnte nicht aktualisiert werden.';

  @override
  String get settingsUnknownSendersChats =>
      'Unbekannte Absender im Posteingang anzeigen';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return 'Ist die Option aus, landen Nachrichten unter $destination.';
  }

  @override
  String messageRequestsWithCount(int count) {
    return 'Unbekannte Absender ($count)';
  }

  @override
  String get providerSpamNotSpam => 'Kein Spam';

  @override
  String get providerSpamPreview => 'Nachricht lesen';

  @override
  String get providerSpamHide => 'Nachricht ausblenden';

  @override
  String get providerSpamMoveQueued =>
      'Verschieben vorgemerkt. Warten auf die Postfachsynchronisierung.';

  @override
  String get providerSpamMoveFailed =>
      'Das Verschieben konnte bei der Synchronisierung nicht abgeschlossen werden und ist weiter vorgemerkt.';

  @override
  String get providerSpamMoveUnavailable =>
      'Diese E-Mail oder ihr Spam-Ordner ist nicht verfügbar. Verbinde das Postfach in den Einstellungen erneut und versuche es noch einmal.';

  @override
  String get providerSpamMoveToSpam => 'Spam';

  @override
  String get spamSourceAxichat => 'In Axichat als Spam markiert';

  @override
  String get spamSourceProvider => 'Im Spam-Ordner deines Anbieters';

  @override
  String get hostedAccessAllowed =>
      'Versand über externe E-Mail-Konten aktiviert';

  @override
  String get hostedAccessIncluded =>
      'Der externe Versand ist kostenlos enthalten';

  @override
  String get hostedAccessRestricted =>
      'Versand über externe E-Mail-Konten für dieses Konto nicht verfügbar';

  @override
  String get hostedAccessUnknown =>
      'Die Sendeberechtigung wurde noch nicht bestätigt';

  @override
  String get hostedAccessSelfHosted => 'Alle Client-Funktionen aktiviert';

  @override
  String get hostedAccessRefresh => 'Berechtigung aktualisieren';

  @override
  String get hostedAccessCredentialsRequired =>
      'Gib dein axi.im-Kontopasswort ein, um die Sendeberechtigung zu prüfen. Passwörter externer E-Mail-Anbieter werden nicht benötigt.';

  @override
  String get hostedAccessAuthenticationFailed =>
      'Das Kontopasswort wurde nicht akzeptiert. Deine Chat-Sitzung bleibt angemeldet.';

  @override
  String get hostedAccessInvalidResponse =>
      'Die Sendeberechtigung konnte wegen einer ungültigen Abrechnungsantwort nicht geprüft werden. Versuche die Aktualisierung erneut.';

  @override
  String get hostedAccessBillingUnavailable =>
      'Der Axichat-Server kann die Sendeberechtigung gerade nicht prüfen.';

  @override
  String get hostedAccessRateLimited =>
      'Zu viele Berechtigungsprüfungen. Warte vor der nächsten Aktualisierung.';

  @override
  String get hostedAccessTemporaryFailure =>
      'Die Sendeberechtigung konnte nicht geprüft werden. Versuche es erneut, sobald eine Verbindung zu Axichat besteht.';

  @override
  String get hostedAccessSyncPending =>
      'Der Zahlungsanbieter hat die Aktualisierung dieses Kontos noch nicht abgeschlossen. Wir prüfen es in Kürze erneut.';

  @override
  String get hostedAccessMailPassword => 'axi.im-E-Mail-Passwort';

  @override
  String get hostedAccessXmppPassword =>
      'axi.im-Chat-Passwort (nur wenn abweichend)';

  @override
  String get chatActionReplyAll => 'Allen antworten';

  @override
  String get chatReplyAllUnavailable =>
      'Die Antwortempfänger konnten nicht gelesen werden. Versuche es erneut, wenn die ursprüngliche E-Mail verfügbar ist.';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      'Das Löschen deines Axichat-Kontos kündigt kein separates Stripe-Abonnement. Verwalte dieses Abonnement separat auf der Website. Die Kontolöschung setzt keine verfügbare Abrechnung voraus.';

  @override
  String get unknownSendersViewAll => 'Alle anzeigen';

  @override
  String get unknownSendersDescription =>
      'Prüfe Unterhaltungen, bevor du sie in den Posteingang verschiebst.';

  @override
  String get searchNoMatches => 'Keine Ergebnisse.';

  @override
  String get chatMarkSenderSpam => 'Absender als Spam markieren';

  @override
  String get unknownSenderPrivacy =>
      'Zum Annehmen in den Posteingang verschieben oder antworten. Deine Datenschutzeinstellungen gelten weiterhin.';

  @override
  String get emailReaderContentUnavailable =>
      'Die ursprüngliche E-Mail ist auf diesem Gerät nicht verfügbar. Verbinde dieses Postfach erneut oder öffne die E-Mail bei deinem Anbieter.';

  @override
  String get emailReaderDownloadRequired =>
      'Lade die E-Mail herunter, um ihren Inhalt zu lesen.';

  @override
  String get searchClear => 'Suche löschen';

  @override
  String get checkSendingAccess => 'E-Mail-Versand prüfen';

  @override
  String get manageSendingAccess => 'E-Mail-Versand';

  @override
  String get unknownSenderReplyNotice =>
      'Wenn du antwortest, wird diese Unterhaltung ebenfalls in den Posteingang verschoben.';

  @override
  String get spamNotSpamAxichat => 'Kein Spam in Axichat';

  @override
  String get spamRestoreAxichatDescription =>
      'Filtert diesen Absender für dein Hauptkonto nicht mehr. Spam/Junk beim Anbieter bleibt unverändert.';

  @override
  String get spamFilterSenderDescription =>
      'Filtert diesen Absender für dein Hauptkonto in Axichat. Anbieterordner bleiben unverändert.';

  @override
  String get commonActionInProgress =>
      'Warte, bis die aktuelle Aktion abgeschlossen ist.';

  @override
  String get commonActionUnavailable =>
      'Diese Aktion ist derzeit nicht verfügbar.';

  @override
  String get chatNavigationFailed =>
      'Der Chat konnte nicht gewechselt werden. Versuche es erneut.';

  @override
  String get emailAddressedTo => 'Adressiert an';

  @override
  String emailAddressedToValue(String address) {
    return 'Adressiert an: $address';
  }

  @override
  String get emailRecipientSearchPlaceholder => 'E-Mail-Adresse oder +Tag';

  @override
  String emailRecipientFindExact(String address) {
    return 'Nachrichten an $address suchen';
  }

  @override
  String get emailRecipientNoSuggestions =>
      'Keine passenden Adressen in heruntergeladenen E-Mails. Gib eine vollständige E-Mail-Adresse ein.';

  @override
  String get emailRecipientRules => 'Regeln';

  @override
  String get emailRecipientRuleCreate => 'Ordnerregel erstellen…';

  @override
  String get emailRecipientRuleEdit => 'Ordnerregel bearbeiten';

  @override
  String get emailRecipientRuleScope =>
      'Passende eingehende E-Mails erscheinen in diesem Ordner und bleiben in ihren Unterhaltungen.';

  @override
  String get emailRecipientRulesEmpty => 'Noch keine Ordnerregeln.';

  @override
  String emailRecipientRuleDestination(String folder) {
    return 'Ordner: $folder';
  }

  @override
  String get emailRecipientRuleDisabled => 'Deaktiviert';

  @override
  String get emailRecipientMailboxUnavailable =>
      'Das Empfangspostfach ist nicht mehr eingerichtet.';

  @override
  String get emailRecipientMailbox => 'Empfangspostfach';

  @override
  String get emailRecipientMailboxChoose => 'Postfach auswählen';

  @override
  String get emailRecipientExactAddress => 'Vollständige Empfängeradresse';

  @override
  String get emailRecipientFolderChoose => 'Ordner auswählen';

  @override
  String get emailRecipientRuleEnabled => 'Aktiviert';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return 'E-Mails mit der Adresse $address in $folder anzeigen.';
  }

  @override
  String get emailRecipientRuleSaveFailed =>
      'Regel konnte nicht gespeichert werden. Prüfe Adresse, Postfach und Ordner und versuche es erneut.';

  @override
  String get emailRecipientFolderUnavailable => 'Ordner nicht verfügbar';

  @override
  String get emailRecipientFindMessages => 'Nachrichten suchen';

  @override
  String get emailRecipientTo => 'An';

  @override
  String get emailFolderRuleHeader => 'Adressfeld';

  @override
  String get emailRecipientRuleAddress => 'An oder Cc';

  @override
  String get emailRecipientCc => 'Cc';

  @override
  String get folderLoadMore => 'Mehr laden';

  @override
  String get folderLoadMessagesFailed =>
      'Nachrichten konnten nicht geladen werden. Versuche es erneut.';

  @override
  String get chatPinRetention => 'Pins bleiben 31 Tage verfügbar';

  @override
  String get draftHistoryLoading => 'Ältere Entwürfe werden geladen…';

  @override
  String get draftHistoryLoadMore => 'Weitere Entwürfe laden';

  @override
  String get draftHistoryRetry => 'Ältere Entwürfe erneut laden';

  @override
  String get draftSentStatusNotSynced =>
      'Sendestatus konnte nicht synchronisiert werden';

  @override
  String get folderLoadingMore => 'Weitere Nachrichten werden geladen…';

  @override
  String get folderSearchOlder => 'Ältere Nachrichten durchsuchen';

  @override
  String get chatMessageNoTextPreview => 'Keine Textvorschau';

  @override
  String get historyEmailTitle => 'E-Mail-Verlauf';

  @override
  String get historyOlderAvailable => 'Weiterer Verlauf verfügbar';

  @override
  String get historyOlderExhausted => 'Keine älteren Nachrichten vorhanden';

  @override
  String get historyOlderUnknown => 'Verbleibender Verlauf unbekannt';

  @override
  String get historyCheckingEmail => 'E-Mail-Verlauf wird geprüft';

  @override
  String get historyImportingEmail => 'E-Mails werden importiert';

  @override
  String get emailSentAs => 'Gesendet als';

  @override
  String get emailRecipientRuleNoMailbox =>
      'Verbinde ein E-Mail-Konto, um eine Regel zu erstellen.';

  @override
  String get emailRecipientRuleConditions =>
      'Fülle ein oder beide Felder aus. In jedem ausgefüllten Feld muss mindestens eine Adresse übereinstimmen.';

  @override
  String get emailRecipientRuleRequired => 'Erforderlich';

  @override
  String get emailRecipientRuleAddressHint => 'E-Mail-Adresse oder Zusatz';

  @override
  String get emailRecipientRuleExampleTag => 'einkauf';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+einkauf@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return 'Gib $tag oder +$tag ein, um nach $example zu filtern.';
  }
}
