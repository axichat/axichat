// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get emailSenderImagePreferenceSaveFailed =>
      'Impossible d’enregistrer la préférence d’affichage des images pour cet expéditeur.';

  @override
  String get syncedSettingOffline =>
      'Reconnectez ce compte pour modifier ce réglage.';

  @override
  String get syncedContactOffline =>
      'Reconnectez ce compte pour modifier les contacts.';

  @override
  String get emailExternalImagesHidden => 'Les images externes sont masquées';

  @override
  String get emailShowImagesOnce => 'Afficher une fois';

  @override
  String get emailAlwaysShowSenderImages =>
      'Toujours afficher pour cet expéditeur';

  @override
  String get attachmentUseDefaults => 'Utiliser les réglages par défaut';

  @override
  String get attachmentDocumentsLabel => 'Documents';

  @override
  String get attachmentArchivesLabel => 'Archives';

  @override
  String attachmentDefaultTypes(String types) {
    return 'Types de fichiers par défaut : $types';
  }

  @override
  String get attachmentNoAutoDownloads => 'Aucun téléchargement automatique';

  @override
  String get attachmentRequestRestriction =>
      'Déplacez cette conversation vers la boîte de réception pour télécharger les pièces jointes.';

  @override
  String get attachmentSpamRestriction =>
      'Les pièces jointes sont indisponibles dans les indésirables.';

  @override
  String get attachmentBlockRestriction =>
      'Débloquez cette conversation pour télécharger les pièces jointes.';

  @override
  String get attachmentImagesInChatsHint =>
      'Télécharger automatiquement les images de la boîte de réception, y compris celles des nouveaux expéditeurs.';

  @override
  String get recipientProtocolConflict =>
      'Retirez ce destinataire avant de choisir un autre mode d’envoi.';

  @override
  String get recipientsPreferEmail => 'Privilégier l’e-mail';

  @override
  String get recipientsPreferXmpp => 'Privilégier XMPP';

  @override
  String get recipientProtocolFixed =>
      'Cette conversation utilise déjà un autre mode d’envoi.';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return 'Impossible de bloquer $address via $protocol.';
  }

  @override
  String get blocklistBlockOn => 'Bloquer sur';

  @override
  String get blocklistOwnXmppAddress =>
      'Vous ne pouvez pas bloquer votre propre adresse XMPP sur ce compte.';

  @override
  String get blocklistAllMyAccounts => 'Tous mes comptes';

  @override
  String get blocklistAddresses => 'Adresses';

  @override
  String get historySentLabel => 'Envoyés';

  @override
  String historyChecked(int n) {
    return '$n vérifiés';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '$n/$total vérifiés';
  }

  @override
  String get historyProviderSentFolder =>
      'Dossier des envois indiqué par le fournisseur';

  @override
  String get historyFolderListHelp => 'Quels dossiers sont proposés ?';

  @override
  String get historyCountHelp => 'Pourquoi les chiffres diffèrent-ils ?';

  @override
  String get historySkippedHelp =>
      'Ces e-mails n’ont été ajoutés à aucune conversation. Leur contenu peut être illisible, leurs adresses non reconnues ou leur adresse d’envoi en attente de confirmation.';

  @override
  String historyStoredCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n messages sur cet appareil',
      one: '1 message sur cet appareil',
      zero: 'Aucun message sur cet appareil pour le moment',
    );
    return '$_temp0';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return 'Dossier des envois actuel : $folder';
  }

  @override
  String get historyUseFolder => 'Utiliser ce dossier';

  @override
  String get historyFolderOptions =>
      'La boîte de réception est importée séparément. Les autres dossiers accessibles sont proposés, sauf ceux marqués comme corbeille, indésirables, brouillons, tous les messages ou suivis. Les autres dossiers restent sur le serveur.';

  @override
  String get historyXmppCheckedHelp =>
      'Les archives peuvent aussi contenir des accusés de réception, des mises à jour de conversation et des messages déjà enregistrés.';

  @override
  String get historyEmailCheckedHelp =>
      'Les messages déjà enregistrés sur cet appareil ne sont pas importés une deuxième fois.';

  @override
  String historyImportedTotal(int n) {
    return '$n importés';
  }

  @override
  String get historySyncFailed => 'Échec de la synchronisation de l’historique';

  @override
  String get historyRetry => 'Réessayer l’importation';

  @override
  String get historyInboxLabel => 'Boîte de réception';

  @override
  String get historyNoSentFolder => 'Dossier des envois indisponible';

  @override
  String get historyReviewAliases => 'Vérifier les alias';

  @override
  String get historySelectSentFolder =>
      'Choisir le dossier des messages envoyés';

  @override
  String get historySentUnavailable =>
      'Aucun dossier de messages envoyés n’est disponible pour l’importation.';

  @override
  String historyConfirmAlias(String address) {
    return 'Utiliser $address comme alias pour l’historique de cette boîte mail';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return 'Le domaine $domain est bloqué. Gérez cette règle dans Paramètres → Liste de blocage.';
  }

  @override
  String get blocklistManage => 'Gérer les blocages';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return 'Le blocage de $address ($scope) a été levé.';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return 'Le blocage de $address ($scope) a été levé. Le blocage reste actif sur $remaining.';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => 'Liste de diffusion';

  @override
  String get homeTabNew => 'Nouveaux';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return 'S’applique à $mailbox.';
  }

  @override
  String get emailGlobalBlockManagement =>
      'Cet expéditeur est bloqué sur tous vos comptes e-mail. Gérez cette règle dans Paramètres → Liste de blocage.';

  @override
  String get blocklistChooseTarget => 'Choisir où bloquer';

  @override
  String get blocklistSaveFailed =>
      'Le serveur a appliqué la modification. La liste de blocage n’a pas pu être enregistrée sur cet appareil.';

  @override
  String get emailBlockAllAccountsDescription =>
      'S’applique à cet expéditeur sur tous vos comptes e-mail dans Axichat.';

  @override
  String get emailBlockRuleChanged =>
      'Le réglage de blocage enregistré a changé.';

  @override
  String get emailBlockProjectionPending =>
      'Enregistré dans Axichat. Les modifications des boîtes mail sont en attente de synchronisation.';

  @override
  String get spamSourceProviderShort => 'Spam du fournisseur';

  @override
  String get spamSourceAxichatShort => 'Règle antispam Axichat';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count comptes d’envoi';
  }

  @override
  String get draftSendingAccountUnselected => 'Compte d’envoi non sélectionné';

  @override
  String get senderNotSaved => 'Absent de vos contacts';

  @override
  String get senderSaved => 'Enregistré dans Contacts';

  @override
  String get senderInChats => 'Dans la boîte de réception';

  @override
  String get senderActionUnavailable =>
      'Cette action n’est pas disponible pour ce compte.';

  @override
  String get senderContactRequired =>
      'Supprimez ce contact avant de déplacer la conversation vers Expéditeurs inconnus.';

  @override
  String get senderContactUpdateFailed =>
      'Impossible de mettre à jour ce contact.';

  @override
  String get providerSpamMovedToInbox =>
      'Déplacé vers la boîte de réception du compte.';

  @override
  String get providerSpamMovedToSpam =>
      'Déplacé vers le dossier indésirables du compte.';

  @override
  String get spamProviderStillFiltered =>
      'Cette conversation reste filtrée dans Axichat.';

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
      other: '$unread messages non lus',
      one: '1 message non lu',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get chatAxichatInviteAddCompact => 'Ajouter une invitation Axichat';

  @override
  String get conversationAccountXmppOnly => 'XMPP uniquement';

  @override
  String get recipientTransportsMixed => 'Mixte';

  @override
  String get recipientModeConflict =>
      'Déplacez ou retirez d’abord les destinataires de l’autre section.';

  @override
  String recipientMoveToTransport(String transport) {
    return 'Déplacer vers $transport';
  }

  @override
  String get noSendingAccountForRecipients =>
      'Aucun compte ne peut joindre tous les destinataires.';

  @override
  String get conversationAccountEmailOnly => 'E-mail uniquement';

  @override
  String get conversationAccountMixedTransports =>
      'Destinataires mixtes non pris en charge';

  @override
  String get conversationAccountDisabled => 'Désactivé dans les paramètres';

  @override
  String get conversationAccountSignInRequired => 'Reconnectez-vous';

  @override
  String get conversationAccountAccessUnknown =>
      'Impossible de confirmer l’autorisation d’envoyer des e-mails';

  @override
  String get conversationAccountPlanRestricted =>
      'Le droit d’envoi externe est indisponible';

  @override
  String get conversationAccountCurrent => 'Actuel';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return 'Retirer $chatTitle de la liste des discussions ? Les messages seront conservés, sauf si vous choisissez aussi de les supprimer.';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Retirer # discussions de la liste ? Les messages seront conservés, sauf si vous choisissez aussi de les supprimer.',
      one:
          'Retirer 1 discussion de la liste ? Les messages seront conservés, sauf si vous choisissez aussi de les supprimer.',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => 'Droit d’envoi';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => 'Indisponible';

  @override
  String get settingsSubscriptionManagement =>
      'Gérez votre abonnement sur axi.chat.';

  @override
  String get chatSettingsChattingWith => 'Discussion avec';

  @override
  String get chatSettingsSendingFrom => 'Envoi depuis';

  @override
  String get linkedAccountsPushNotice =>
      'Les notifications des comptes connectés dépendent de la recherche de nouveaux messages par cet appareil.';

  @override
  String get meetingConferenceLabel => 'Accès en ligne';

  @override
  String get meetingConferenceLinkLabel => 'Lien vidéo ou appel';

  @override
  String get meetingJoinConference => 'Rejoindre la réunion';

  @override
  String get meetingDialInLabel => 'Accès téléphonique';

  @override
  String get meetingEventPageLabel => 'Page de l’événement';

  @override
  String get meetingConferenceInvalid =>
      'Saisissez un lien d’appel valide et complet.';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return 'Supprimer $chatTitle et ses messages uniquement sur cet appareil ?';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Supprimer # discussions et leurs messages uniquement sur cet appareil ?',
      one:
          'Supprimer 1 discussion et ses messages uniquement sur cet appareil ?',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => 'Tâches terminées masquées.';

  @override
  String get calendarCompletedTasksShown => 'Tâches terminées affichées.';

  @override
  String get calendarNothingToUndo => 'Aucune modification à annuler.';

  @override
  String get calendarNothingToRedo => 'Aucune modification à rétablir.';

  @override
  String get calendarAlreadyOnToday =>
      'Le calendrier affiche déjà la journée d’aujourd’hui.';

  @override
  String get chatDeleteForMe => 'Supprimer sur cet appareil';

  @override
  String get chatDeleteForMeConfirm =>
      'Supprimer ce message de cet appareil ? Il restera sur vos autres appareils.';

  @override
  String get chatDeleteEmail => 'Supprimer l’e-mail';

  @override
  String get chatMailboxDeletionUnavailable =>
      'Impossible d’identifier la copie de cet e-mail dans la boîte mail.';

  @override
  String get chatDeleteEmailConfirm =>
      'Supprimer cet e-mail de cet appareil et de votre boîte mail ? Les copies téléchargées sur d’autres appareils peuvent rester.';

  @override
  String get chatDeletionSuccess => 'Message supprimé.';

  @override
  String get chatDeletionFailed =>
      'Impossible de supprimer le message. Réessayez.';

  @override
  String get notificationChannelTransfers => 'Transferts';

  @override
  String get calendarPriorityLabel => 'Priorité';

  @override
  String get keyboardShortcutNextControl => 'Contrôle suivant';

  @override
  String get keyboardShortcutPreviousControl => 'Contrôle précédent';

  @override
  String get keyboardShortcutNextRegion => 'Section suivante';

  @override
  String get keyboardShortcutPreviousRegion => 'Section précédente';

  @override
  String get keyboardShortcutMoveWithinList =>
      'Naviguer dans les listes et les menus';

  @override
  String get keyboardShortcutCloseSurface =>
      'Fermer le menu ou la boîte de dialogue';

  @override
  String get keyboardShortcutAddRecipient => 'Ajouter un destinataire';

  @override
  String get chatAxichatInviteAction => 'Inviter sur Axichat';

  @override
  String get chatAxichatInvitePrompt => 'Inviter sur Axichat';

  @override
  String get chatAxichatInviteAdd => 'Ajouter le texte d’invitation';

  @override
  String get chatAxichatInviteDismiss => 'Masquer la suggestion d’invitation';

  @override
  String chatAxichatInviteBody(String url) {
    return 'Écris-moi sur Axichat : $url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed =>
      'Impossible de mettre à jour votre préférence d’invitation. Veuillez réessayer.';

  @override
  String get calendarReminderInactiveStart =>
      'Inactif tant qu’aucune heure de début n’est définie.';

  @override
  String get calendarReminderInactiveDeadline =>
      'Inactif tant qu’aucune échéance n’est définie.';

  @override
  String get calendarReminderSelectionInactive =>
      'Les rappels restent inactifs pour les tâches sans heure de début ou échéance correspondante.';

  @override
  String get meetingLocalRemindersTitle => 'Vos rappels';

  @override
  String get meetingReminderSaveFailed =>
      'Impossible d’enregistrer vos rappels. Réessayez.';

  @override
  String get meetingEndedReadOnly =>
      'Cette réunion est terminée. Vous ne pouvez plus la modifier.';

  @override
  String get meetingReminderNotSaved =>
      'Les modifications de vos rappels n’ont pas été enregistrées avant la fin de la réunion.';

  @override
  String get meetingReviewOutdated =>
      'La réunion a changé pendant la vérification. Vérifiez-la à nouveau avant l’envoi.';

  @override
  String get meetingPreviousSendCompleted =>
      'E-mail précédent transmis pour envoi';

  @override
  String get meetingPreviousSendFailed => 'Envoi précédent : échec';

  @override
  String get meetingPreviousSendNotAttempted => 'Envoi précédent : non tenté';

  @override
  String get meetingFloatingTimeZoneHint =>
      'Laissez vide pour une heure sans fuseau horaire.';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => 'Fichier';

  @override
  String get desktopMenuEdit => 'Édition';

  @override
  String get desktopMenuView => 'Présentation';

  @override
  String get desktopMenuWindow => 'Fenêtre';

  @override
  String get desktopMenuSettings => 'Paramètres…';

  @override
  String get commonUndo => 'Annuler';

  @override
  String get commonRedo => 'Rétablir';

  @override
  String get homeTabChats => 'Conversations';

  @override
  String get homeTabContacts => 'Contacts';

  @override
  String get homeBottomNavHome => 'Accueil';

  @override
  String get homeTabDrafts => 'Brouillons';

  @override
  String get homeTabFolders => 'Dossiers';

  @override
  String get homeTabImportant => 'Importants';

  @override
  String get homeTabSpam => 'Indésirables';

  @override
  String get homeTabBlocked => 'Bloqués';

  @override
  String get homeFoldersCustomComingSoon =>
      'Les dossiers personnalisés arrivent bientôt';

  @override
  String get folderPickerTitle => 'Ajouter au dossier';

  @override
  String get folderPickerEmpty =>
      'Créez un dossier pour enregistrer ce message.';

  @override
  String get folderPickerAddFailed =>
      'Impossible d’ajouter ce message au dossier.';

  @override
  String get folderPickerUpdateFailed =>
      'Impossible de mettre à jour ce dossier.';

  @override
  String get folderPickerRuleDerived => 'Appliqué par une règle de contact';

  @override
  String get folderSystemReceipts => 'Reçus';

  @override
  String get folderSystemMarketing => 'Marketing';

  @override
  String get folderSystemNewsletters => 'Lettres d’information';

  @override
  String get folderCreateTitle => 'Nouveau dossier';

  @override
  String get folderCreateAction => 'Créer';

  @override
  String get folderCreateAndAddAction => 'Créer et ajouter';

  @override
  String get folderCreateFailed => 'Impossible de créer ce dossier.';

  @override
  String get folderNameLabel => 'Nom du dossier';

  @override
  String get folderNameEmptyError => 'Saisissez un nom de dossier.';

  @override
  String get folderNameReservedError => 'Ce nom de dossier est réservé.';

  @override
  String get folderNameDuplicateError =>
      'Un dossier portant ce nom existe déjà.';

  @override
  String get folderNameTooLongError =>
      'Les noms de dossier doivent faire 128 octets ou moins.';

  @override
  String get folderMessagesEmpty =>
      'Aucun message dans ce dossier pour le moment';

  @override
  String get folderRemoveMessage => 'Retirer du dossier';

  @override
  String get folderRemoveMessageFailed =>
      'Impossible de retirer ce message du dossier.';

  @override
  String get contactFolderRuleAction => 'Classer les éléments entrants dans...';

  @override
  String get contactFolderRuleMessagesAction =>
      'Classer les messages entrants dans...';

  @override
  String get contactFolderRuleEmailsAction =>
      'Classer les e-mails entrants dans...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction =>
      'Classer les messages et e-mails entrants dans...';

  @override
  String get contactFolderRuleTitle =>
      'Classer les éléments entrants dans un dossier';

  @override
  String get contactFolderRuleMessagesTitle =>
      'Classer les messages entrants dans un dossier';

  @override
  String get contactFolderRuleEmailsTitle =>
      'Classer les e-mails entrants dans un dossier';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle =>
      'Classer les messages et e-mails entrants dans un dossier';

  @override
  String get contactFolderRuleClear => 'Effacer la règle';

  @override
  String get contactFolderRuleFailed =>
      'Impossible de mettre à jour la règle de dossier de ce contact.';

  @override
  String get homeNoModules => 'Aucun module disponible';

  @override
  String get homeRailShowMenu => 'Afficher le menu';

  @override
  String get homeRailHideMenu => 'Masquer le menu';

  @override
  String get homeSplitResizeLeftPane => 'Redimensionner le volet gauche';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return 'Largeur du volet gauche : $percent %';
  }

  @override
  String get homeRailCalendar => 'Calendrier';

  @override
  String get homeSyncTooltip => 'Synchroniser maintenant';

  @override
  String get homeSearchPlaceholderTabs => 'Rechercher dans les onglets';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return 'Rechercher $tab';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder =>
      'Rechercher les messages sur cet appareil';

  @override
  String homeSearchFilterLabel(Object filter) {
    return 'Filtre : $filter';
  }

  @override
  String get blocklistFilterAll => 'Tous bloqués';

  @override
  String get draftsFilterAll => 'Tous les brouillons';

  @override
  String get draftsFilterAttachments => 'Avec pièces jointes';

  @override
  String get chatsFilterAll => 'Toutes les conversations';

  @override
  String get chatsFilterContacts => 'Carnet';

  @override
  String get chatsFilterNonContacts => 'Hors contacts';

  @override
  String get chatsFilterXmppOnly => 'XMPP uniquement';

  @override
  String get chatsFilterEmailOnly => 'E-mail uniquement';

  @override
  String get chatsFilterHidden => 'Masqués';

  @override
  String get spamFilterAll => 'Tous les indésirables';

  @override
  String get spamFilterEmail => 'E-mail';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => 'Direct uniquement';

  @override
  String get chatFilterAllWithContact => 'Tout avec contact';

  @override
  String get chatSearchMessages => 'Rechercher des messages';

  @override
  String get chatSearchOnDeviceEmailPlaceholder =>
      'Rechercher les e-mails sur cet appareil';

  @override
  String get chatSearchSortNewestFirst => 'Plus récents en premier';

  @override
  String get chatSearchSortOldestFirst => 'Plus anciens en premier';

  @override
  String get chatSearchAnySubject => 'N\'importe quel objet';

  @override
  String get chatSearchExcludeSubject => 'Exclure l\'objet';

  @override
  String get chatSearchImportantOnly => 'Importants uniquement';

  @override
  String get chatSearchFailed => 'Recherche échouée';

  @override
  String get chatSearchInProgress => 'Recherche…';

  @override
  String get chatSearchEmptyPrompt =>
      'Les résultats apparaîtront dans la conversation.';

  @override
  String get chatSearchNoMatches =>
      'Aucun résultat. Ajustez les filtres ou essayez une autre requête.';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats affichés ci-dessous.',
      one: '$count résultat affiché ci-dessous.',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return 'Importez l’historique e-mail depuis $location pour inclure les e-mails plus anciens.';
  }

  @override
  String filterTooltip(Object label) {
    return 'Filtrer • $label';
  }

  @override
  String get chatSearchClose => 'Fermer la recherche';

  @override
  String get chatEmailWebViewTipTitle => 'Voir l’e-mail complet';

  @override
  String get chatEmailWebViewTipDescription =>
      'Touchez la bulle du message pour ouvrir l’affichage complet de l’e-mail.';

  @override
  String get commonSearch => 'Rechercher';

  @override
  String get commonClear => 'Effacer';

  @override
  String get commonCancel => 'Annuler';

  @override
  String get commonConnect => 'Connecter';

  @override
  String get commonSort => 'Tri';

  @override
  String get commonFilter => 'Filtre';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label : $value';
  }

  @override
  String get spamEmpty => 'Pas encore de spam';

  @override
  String get spamMoveToInbox => 'Non indésirable';

  @override
  String get spamMoveToastTitle => 'Mis à jour';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat ne marque plus $chatTitle comme indésirable.';
  }

  @override
  String get chatSpamUpdateFailed => 'Échec de la mise à jour du statut spam.';

  @override
  String chatSpamSent(Object chatTitle) {
    return '$chatTitle envoyé en indésirable.';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return 'Filtre de l’expéditeur supprimé pour $chatTitle.';
  }

  @override
  String get chatSpamReportedTitle => 'Signalé';

  @override
  String get chatSpamRestoredTitle => 'Rétabli';

  @override
  String get chatMembersLoading => 'Chargement des membres';

  @override
  String get chatMembersLoadingEllipsis => 'Chargement des membres…';

  @override
  String get chatAttachmentConfirmTitle => 'Charger la pièce jointe ?';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return 'Charge uniquement les pièces jointes d\'expéditeurs fiables.\n\nCharger les pièces jointes de $sender ?';
  }

  @override
  String get chatAttachmentConfirmButton => 'Charger';

  @override
  String get attachmentGalleryRosterTrustLabel =>
      'Télécharger automatiquement les fichiers de cet utilisateur';

  @override
  String get attachmentGalleryRosterTrustHint =>
      'Vous pouvez désactiver cela plus tard dans les paramètres du chat.';

  @override
  String get attachmentGalleryChatTrustLabel =>
      'Toujours autoriser les pièces jointes dans ce chat';

  @override
  String get attachmentGalleryChatTrustHint =>
      'Vous pouvez désactiver cela plus tard dans les paramètres du chat.';

  @override
  String get attachmentGalleryRosterErrorTitle =>
      'Impossible d’ajouter le contact';

  @override
  String get attachmentGalleryRosterErrorMessage =>
      'Cette pièce jointe a été téléchargée une fois, mais les téléchargements automatiques sont toujours désactivés.';

  @override
  String get attachmentGalleryErrorMessage =>
      'Impossible de charger les pièces jointes.';

  @override
  String get attachmentGallerySortFilterLabel => 'Tri';

  @override
  String get attachmentGalleryTypeFilterLabel => 'Type';

  @override
  String get attachmentGallerySourceFilterLabel => 'Source';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter : $value';
  }

  @override
  String get attachmentGalleryAllLabel => 'Tous';

  @override
  String get attachmentGalleryImagesLabel => 'Photos';

  @override
  String get attachmentGalleryVideosLabel => 'Vidéos';

  @override
  String get attachmentGalleryFilesLabel => 'Fichiers';

  @override
  String get attachmentGallerySentLabel => 'Envoyé';

  @override
  String get attachmentGalleryReceivedLabel => 'Reçu';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => 'Vue grille';

  @override
  String get attachmentGalleryLayoutListLabel => 'Vue liste';

  @override
  String get attachmentGallerySortNameAscLabel => 'Nom A-Z';

  @override
  String get attachmentGallerySortNameDescLabel => 'Nom Z-A';

  @override
  String get attachmentGallerySortSizeAscLabel =>
      'Taille du plus petit au plus grand';

  @override
  String get attachmentGallerySortSizeDescLabel =>
      'Taille du plus grand au plus petit';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder =>
      'Rechercher les pièces jointes sur cet appareil';

  @override
  String get chatOpenLinkTitle => 'Ouvrir un lien externe ?';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return 'Ouvrir cette adresse ?\n$url\n\nDestination : $host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return 'Vérifiez attentivement cette adresse avant de l’ouvrir :\n$url\n\nDestination : $host';
  }

  @override
  String get chatOpenLinkConfirm => 'Ouvrir le lien';

  @override
  String chatInvalidLink(Object url) {
    return 'Lien invalide : $url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return 'Impossible d\'ouvrir $host';
  }

  @override
  String get chatSaveAsDraft => 'Enregistrer comme brouillon';

  @override
  String get chatDraftUnavailable =>
      'Les brouillons ne sont pas disponibles pour le moment.';

  @override
  String get chatDraftMissingContent =>
      'Ajoute un message, un objet ou une pièce jointe avant d\'enregistrer.';

  @override
  String get chatDraftSaved => 'Enregistré dans Brouillons.';

  @override
  String get chatDraftSaveFailed =>
      'Échec de l\'enregistrement du brouillon. Réessaie.';

  @override
  String get chatInvitePermissionDenied =>
      'Vous n’avez pas la permission d’inviter des utilisateurs dans ce salon.';

  @override
  String get chatInviteDomainRestricted =>
      'Les invitations sont limitées au domaine de votre compte.';

  @override
  String get chatInviteAlreadyMember => 'L’utilisateur est déjà membre.';

  @override
  String get chatInviteSent => 'Invitation envoyée.';

  @override
  String get chatInviteSendFailed => 'Échec de l’envoi de l’invitation.';

  @override
  String get chatInviteRevoked => 'Invitation révoquée';

  @override
  String get chatInviteRevokeFailed =>
      'Échec de la révocation de l’invitation.';

  @override
  String get chatInviteJoinSuccess => 'Salon rejoint.';

  @override
  String get chatInviteJoinFailed => 'Impossible de rejoindre le salon.';

  @override
  String get chatNicknameUpdated => 'Pseudo mis à jour.';

  @override
  String get chatNicknameUpdateFailed => 'Impossible de modifier le pseudo.';

  @override
  String get chatLeaveRoomFailed => 'Impossible de quitter le salon.';

  @override
  String get chatDestroyRoomFailed => 'Impossible de supprimer le salon.';

  @override
  String get chatRoomAvatarPermissionDenied =>
      'Vous n’avez pas la permission de mettre à jour l’avatar du salon.';

  @override
  String get chatRoomAvatarUpdated => 'Avatar du salon mis à jour.';

  @override
  String get chatRoomAvatarUpdateFailed =>
      'Impossible de mettre à jour l’avatar du salon.';

  @override
  String get chatPinPermissionDenied =>
      'Vous n’avez pas la permission d’épingler des messages dans ce salon.';

  @override
  String get chatMessageSentAgain => 'Message renvoyé.';

  @override
  String get chatMessageForwarded => 'Message transféré.';

  @override
  String get chatMessageForwardFailed => 'Impossible de transférer le message.';

  @override
  String get chatMessageAddedToFolder => 'Message ajouté au dossier.';

  @override
  String get chatMessageAddToFolderFailed =>
      'Impossible d’ajouter le message au dossier.';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return '$action demandé pour $nickname.';
  }

  @override
  String get chatModerationFailed =>
      'Impossible d’effectuer cette action. Vérifiez les permissions ou la connexion.';

  @override
  String get chatAttachmentInaccessible =>
      'Le fichier sélectionné est inaccessible.';

  @override
  String get chatAttachmentFailed => 'Impossible de joindre le fichier.';

  @override
  String get chatAttachmentView => 'Voir';

  @override
  String get chatAttachmentRetry => 'Relancer l\'envoi';

  @override
  String get chatAttachmentRemove => 'Supprimer la pièce jointe';

  @override
  String get commonClose => 'Fermer';

  @override
  String get toastWhoopsTitle => 'Oups';

  @override
  String get toastHeadsUpTitle => 'Attention';

  @override
  String get toastAllSetTitle => 'C\'est fait';

  @override
  String get chatRoomMembers => 'Membres de la salle';

  @override
  String get chatCloseSettings => 'Fermer les réglages';

  @override
  String get chatSettings => 'Réglages du chat';

  @override
  String get chatEmptySearch => 'Aucun résultat';

  @override
  String get chatEmptyMessages => 'Aucun message';

  @override
  String get chatNoMessagePreview => 'Aucun aperçu du message';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      'Le chargement des e-mails prend plus de temps que d’habitude. Vérifiez votre connexion. S’il manque d’anciens e-mails, utilisez Importer l’historique des e-mails dans Paramètres → Données.';

  @override
  String get chatComposerEmailHint => 'Envoyer un message e-mail';

  @override
  String get chatComposerEmailWatermark => 'Envoyé depuis Axichat';

  @override
  String get chatComposerDropFiles => 'Déposez les fichiers';

  @override
  String get chatTransportChoiceTitle => 'Choisir le mode d’envoi';

  @override
  String chatTransportChoiceMessage(Object address) {
    return 'Comment souhaitez-vous envoyer votre message à $address ?';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => 'Envoyer un message';

  @override
  String chatComposerFromHint(Object address) {
    return 'Envoi depuis $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle =>
      'Commencer un nouveau message ?';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      'Cette réponse ne peut pas conserver de manière fiable le fil de discussion si elle est envoyée depuis le compte sélectionné. Vous pouvez supprimer la citation et l’envoyer comme un nouveau message.';

  @override
  String get chatCrossAccountReplyStartNew => 'Commencer un nouveau message';

  @override
  String get chatComposerEmptyMessage => 'Le message ne peut pas être vide.';

  @override
  String get chatComposerEmailUnavailable =>
      'L\'envoi d\'e-mails n\'est pas disponible dans ce chat.';

  @override
  String get chatComposerFileUploadUnavailable =>
      'Le téléversement de fichiers n\'est pas disponible sur ce serveur.';

  @override
  String get chatComposerSelectRecipient =>
      'Sélectionnez au moins un destinataire.';

  @override
  String get chatComposerEmailRecipientUnavailable =>
      'L\'e-mail n\'est pas disponible pour un ou plusieurs destinataires.';

  @override
  String get chatComposerEmailAttachmentRecipientRequired =>
      'Ajoutez un destinataire e-mail pour envoyer des pièces jointes.';

  @override
  String get chatComposerDraftRecipientsUnavailable =>
      'Impossible de déterminer les destinataires de ce brouillon.';

  @override
  String get chatComposerSendFailed =>
      'Impossible d\'envoyer le message. Veuillez réessayer.';

  @override
  String composerSendFailedTo(String names) {
    return 'Échec de l’envoi à $names.';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return 'Impossible de confirmer l’envoi à $names.';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return 'Aucune tentative d’envoi à $names.';
  }

  @override
  String get chatComposerPartialSendWarning =>
      'Une partie du contenu a peut-être déjà été envoyée. Renvoyer ce brouillon peut créer des doublons.';

  @override
  String get chatComposerAttachmentBundleFailed =>
      'Impossible de regrouper les pièces jointes. Veuillez réessayer.';

  @override
  String get chatEmailOfflineRetryMessage =>
      'L\'e-mail est hors ligne. Réessayez une fois la synchronisation rétablie.';

  @override
  String get chatEmailOfflineDraftsFallback =>
      'L\'e-mail est hors ligne. Les messages seront enregistrés dans les brouillons jusqu\'au retour de la connexion.';

  @override
  String get chatEmailSyncRefreshing =>
      'La synchronisation des e-mails s\'actualise...';

  @override
  String get chatEmailSyncFailed =>
      'La synchronisation des e-mails a échoué. Veuillez réessayer.';

  @override
  String get chatReadOnly => 'Lecture seule';

  @override
  String get chatUnarchivePrompt =>
      'Désarchive pour envoyer de nouveaux messages.';

  @override
  String get chatEmojiPicker => 'Sélecteur d\'emojis';

  @override
  String get emojiSkinTone => 'Teint';

  @override
  String get emojiSkinToneAsShown => 'Tel qu’affiché';

  @override
  String get emojiSkinToneLight => 'Clair';

  @override
  String get emojiSkinToneMediumLight => 'Moyennement clair';

  @override
  String get emojiSkinToneMedium => 'Moyen';

  @override
  String get emojiSkinToneMediumDark => 'Moyennement foncé';

  @override
  String get emojiSkinToneDark => 'Foncé';

  @override
  String get emojiNoRecents => 'Aucun emoji récent';

  @override
  String get emojiCategoryRecent => 'Récents';

  @override
  String get emojiCategorySmileys => 'Émoticônes et personnes';

  @override
  String get emojiCategoryAnimals => 'Animaux et nature';

  @override
  String get emojiCategoryFoods => 'Aliments et boissons';

  @override
  String get emojiCategoryActivities => 'Activités';

  @override
  String get emojiCategoryTravel => 'Voyages et lieux';

  @override
  String get emojiCategoryObjects => 'Objets';

  @override
  String get emojiCategorySymbols => 'Symboles';

  @override
  String get emojiCategoryFlags => 'Drapeaux';

  @override
  String get emojiBackspace => 'Retour arrière';

  @override
  String get calendarLocationHistorySuggestion => 'Depuis vos tâches';

  @override
  String get calendarLocationSuggestedSuggestion => 'Suggestion';

  @override
  String get chatShowingDirectOnly => 'Affichage direct uniquement';

  @override
  String get chatShowingAll => 'Afficher tous les messages';

  @override
  String get chatMuteNotifications => 'Couper les notifications';

  @override
  String get chatEnableNotifications => 'Activer les notifications';

  @override
  String get chatMoveToInbox => 'Déplacer vers la boîte de réception';

  @override
  String get chatReportSpam => 'Marquer comme spam';

  @override
  String get chatInvite => 'Invitation';

  @override
  String get chatReactionsNone => 'Pas encore de réaction';

  @override
  String get chatReactionsPrompt =>
      'Appuie sur une réaction pour ajouter ou retirer la tienne';

  @override
  String get chatReactionsPick => 'Choisis un emoji pour réagir';

  @override
  String get chatMucReferencePending =>
      'En attente de la confirmation du salon avant que les réponses, les épinglages et les réactions soient disponibles.';

  @override
  String get chatMucReferenceUnavailable =>
      'Les réponses, les épinglages et les réactions seront disponibles une fois que le salon aura confirmé ce message.';

  @override
  String get chatActionReply => 'Répondre';

  @override
  String get chatActionForward => 'Transférer';

  @override
  String get chatActionResend => 'Renvoyer';

  @override
  String get chatActionSendAgain => 'Envoyer à nouveau...';

  @override
  String get chatActionEdit => 'Modifier';

  @override
  String get chatActionRevoke => 'Révoquer';

  @override
  String get chatActionCopy => 'Copier';

  @override
  String get chatActionCopySubject => 'Copier l’objet';

  @override
  String get chatActionShare => 'Partager';

  @override
  String get chatActionAddToCalendar => 'Ajouter au calendrier';

  @override
  String get chatCalendarTaskCopyActionLabel => 'Copier dans le calendrier';

  @override
  String get chatCalendarTaskImportConfirmTitle => 'Ajouter au calendrier ?';

  @override
  String get chatCalendarTaskImportConfirmMessage =>
      'Cette tâche vient du chat. Ajoutez-la à votre calendrier pour la gérer ou la modifier.';

  @override
  String get chatCalendarTaskImportConfirmLabel => 'Ajouter au calendrier';

  @override
  String get chatCalendarTaskImportCancelLabel => 'Pas maintenant';

  @override
  String get chatCalendarTaskCopyUnavailableMessage =>
      'Le calendrier n\'est pas disponible.';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage => 'Tâche déjà ajoutée.';

  @override
  String get chatCalendarTaskCopySuccessMessage => 'Tâche copiée.';

  @override
  String get chatActionDetails => 'Détails';

  @override
  String get chatActionSelect => 'Sélectionner';

  @override
  String get chatActionReact => 'Réagir';

  @override
  String get chatContactRenameAction => 'Renommer';

  @override
  String get chatContactEditAction => 'Modifier le contact';

  @override
  String get chatContactRenameTooltip => 'Renommer le contact';

  @override
  String get chatVerifiedServerAnnouncementTooltip =>
      'Annonce serveur vérifiée';

  @override
  String get chatContactRenameTitle => 'Renommer le contact';

  @override
  String get chatContactRenameDescription =>
      'Choisissez le nom à afficher pour ce contact.';

  @override
  String get chatContactRenamePlaceholder => 'Nom affiché';

  @override
  String get chatContactRenameReset => 'Réinitialiser par défaut';

  @override
  String get chatContactRenameSave => 'Enregistrer';

  @override
  String get chatContactRenameSuccess => 'Nom affiché mis à jour';

  @override
  String get chatContactRenameFailure => 'Impossible de renommer le contact';

  @override
  String get chatComposerSemantics => 'Saisie du message';

  @override
  String get draftSaved => 'Brouillon enregistré';

  @override
  String get draftAutosaved => 'Enregistré';

  @override
  String get draftAutosaving => 'Enregistrement automatique…';

  @override
  String get draftAutosave => 'Enregistrement automatique';

  @override
  String get draftErrorTitle => 'Oups';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': 'Bleu',
      'gray': 'Gris',
      'green': 'Vert',
      'neutral': 'Neutre',
      'orange': 'Orange',
      'red': 'Rouge',
      'rose': 'Rose',
      'slate': 'Ardoise',
      'stone': 'Pierre',
      'violet': 'Violet',
      'yellow': 'Jaune',
      'zinc': 'Zinc',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => 'Nom de l’offre indisponible';

  @override
  String get draftEmptyTitle => 'Brouillon vide';

  @override
  String settingsOverridesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exceptions de discussion',
      one: '1 exception de discussion',
    );
    return '$_temp0';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return 'Nom d’expéditeur par défaut : $name';
  }

  @override
  String get chatEncryptionSummary =>
      'Chiffrer le texte et les fichiers avec OMEMO.';

  @override
  String get emailRecipientRulesIntro =>
      'Regroupez les e-mails reçus selon leur adresse De, À ou Cc.';

  @override
  String get draftNoRecipients => 'Aucun destinataire';

  @override
  String get draftSeparateEmails =>
      'Chaque destinataire reçoit un e-mail séparé.';

  @override
  String get draftSeparateEmailsMixed =>
      'Les destinataires par e-mail reçoivent chacun un message séparé.';

  @override
  String get draftSubjectSemantics => 'Objet de l’e-mail';

  @override
  String get draftSubjectHintOptional => 'Objet (facultatif)';

  @override
  String get draftMessageSemantics => 'Corps du message';

  @override
  String get draftMessageHint => 'Saisissez un message';

  @override
  String get draftSendingStatus => 'Envoi...';

  @override
  String get draftSendingEllipsis => 'Envoi…';

  @override
  String get draftSend => 'Envoyer le brouillon';

  @override
  String get emailSendConfirmTitle => 'Vérifier l’e-mail avant l’envoi';

  @override
  String get emailSendConfirmMessage =>
      'Confirmez les destinataires et le contenu ci-dessous avant l’envoi.';

  @override
  String get emailSendConfirmRecipientsLabel => 'Destinataires';

  @override
  String get emailSendConfirmBodyLabel => 'Contenu';

  @override
  String get emailSendConfirmEmptyBody => '(Aucun contenu)';

  @override
  String get emailSendConfirmDontShowAgain => 'Ne plus afficher';

  @override
  String get draftDiscard => 'Supprimer';

  @override
  String get draftGoBack => 'Revenir';

  @override
  String get conversationSendingAccount => 'Compte d’envoi';

  @override
  String get conversationChooseAccount => 'Choisir le compte d’envoi';

  @override
  String get conversationOpenWith => 'Ouvrir avec';

  @override
  String get conversationAccountUnavailable => 'Compte indisponible';

  @override
  String conversationPrincipalOnly(String account) {
    return 'Cette action est disponible uniquement via $account. Les comptes liés ne sont pas pris en charge.';
  }

  @override
  String get chatSettingsSafety => 'Sécurité';

  @override
  String get draftSave => 'Enregistrer le brouillon';

  @override
  String get recipientOpenGroupChat =>
      'Ouvrez la discussion de groupe pour y envoyer un message.';

  @override
  String get draftGroupUnsupported =>
      'L’enregistrement de brouillons n’est pas disponible pour les discussions de groupe.';

  @override
  String get draftDuplicate => 'Dupliquer le brouillon';

  @override
  String get draftDuplicated => 'Brouillon dupliqué.';

  @override
  String get draftDuplicateFailed => 'Impossible de dupliquer le brouillon.';

  @override
  String get draftUnsavedChangesTitle => 'Modifications non enregistrées';

  @override
  String get draftAttachmentInaccessible =>
      'Le fichier sélectionné n’est pas accessible.';

  @override
  String get draftAttachmentFailed => 'Impossible de joindre le fichier.';

  @override
  String get draftDiscarded => 'Brouillon supprimé.';

  @override
  String get draftDiscardFailed =>
      'Impossible de supprimer le brouillon. Réessaie.';

  @override
  String get draftSendFailed => 'Échec de l’envoi du brouillon.';

  @override
  String get draftSendInProgress =>
      'Ce brouillon est toujours en cours d’envoi. Attendez la fin de l’envoi avant de le rouvrir ou de le modifier.';

  @override
  String get draftConflictTitle => 'Choisir le brouillon à conserver';

  @override
  String get draftConflictDescription =>
      'Ce brouillon a été modifié sur plusieurs appareils. Choisis une version complète. Les versions ne seront pas fusionnées.';

  @override
  String get draftConflictDiscardedVersion => 'Brouillon supprimé';

  @override
  String get draftConflictSentVersion => 'Brouillon envoyé';

  @override
  String get draftConflictKeepVersion => 'Conserver cette version';

  @override
  String get draftConflictChanged =>
      'Le conflit a changé. Vérifie les dernières versions.';

  @override
  String get draftConflictUnavailable =>
      'Le conflit de brouillon n’est pas disponible. Réessaie.';

  @override
  String get draftConflictSendBlocked =>
      'Rouvre ce brouillon et vérifie-le avant de l’envoyer.';

  @override
  String get draftSyncPayloadTooLarge =>
      'Trop volumineux pour la synchronisation';

  @override
  String get draftSyncAttachmentUnavailable => 'Pièce jointe indisponible';

  @override
  String get messageXmppContentTooLong =>
      'Ce message est trop volumineux pour être envoyé via XMPP. Raccourcissez le message ou le contenu cité.';

  @override
  String get messageEmailSubjectTooLong =>
      'L’objet de l’e-mail est trop long. Raccourcissez-le avant l’envoi.';

  @override
  String get messageReactionLimitReached =>
      'Vous avez atteint la limite de réactions pour ce message. Retirez une de vos réactions avant d’en ajouter une autre.';

  @override
  String get draftSyncFailed => 'Impossible de synchroniser';

  @override
  String draftLastModified(String timestamp) {
    return 'Dernière modification : $timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry =>
      'Fermez ce brouillon, puis réessayez de le synchroniser.';

  @override
  String get draftSyncRetryFailed =>
      'La synchronisation du brouillon n’a pas pu être relancée.';

  @override
  String get draftSearchOlder => 'Rechercher dans les anciens brouillons';

  @override
  String get draftLoadOlder => 'Charger les anciens brouillons';

  @override
  String get draftHistoryPageChecked => 'Anciens brouillons vérifiés';

  @override
  String get draftHistoryCheckAgain => 'Aucun autre brouillon trouvé';

  @override
  String get draftHistoryLoadFailed =>
      'Impossible de charger les anciens brouillons';

  @override
  String get draftRefreshIncomplete =>
      'Certaines mises à jour des brouillons ne sont pas encore chargées.';

  @override
  String get draftHistoryReconnect =>
      'Reconnectez-vous pour charger les anciens brouillons.';

  @override
  String get draftHistoryUnavailable =>
      'L’historique des brouillons est indisponible pour ce compte.';

  @override
  String get emailSubmissionUnknown =>
      'Axichat n’a pas pu confirmer si cet e-mail a été envoyé. Le renvoyer pourrait créer un doublon.';

  @override
  String get emailSubmissionLocalRecordFailed =>
      'L’e-mail a été accepté pour envoi, mais Axichat n’a pas pu enregistrer son état sur cet appareil.';

  @override
  String get draftOpen => 'Ouvrir le brouillon';

  @override
  String get draftPartialSendNotice =>
      'Une partie du contenu a peut-être déjà été envoyée. Renvoyer ce brouillon peut créer des doublons.';

  @override
  String get draftSent => 'Envoyé';

  @override
  String get draftSentClearFailed =>
      'Le message a été envoyé, mais le brouillon enregistré n’a pas pu être supprimé. Supprime-le avant de continuer à écrire.';

  @override
  String get draftValidationNoContent =>
      'Ajoutez un objet, un message ou une pièce jointe';

  @override
  String draftFileMissing(Object path) {
    return 'Le fichier n’existe plus à $path.';
  }

  @override
  String get draftAttachmentPreview => 'Aperçu';

  @override
  String get draftRemoveAttachment => 'Supprimer la pièce jointe';

  @override
  String get draftNoAttachments => 'Aucune pièce jointe pour le moment';

  @override
  String get draftAttachmentsLabel => 'Pièces jointes';

  @override
  String get draftAddAttachment => 'Ajouter une pièce jointe';

  @override
  String draftTaskDue(Object date) {
    return 'Échéance $date';
  }

  @override
  String get draftTaskNoSchedule => 'Aucune planification';

  @override
  String get draftTaskUntitled => 'Tâche sans titre';

  @override
  String get chatBack => 'Retour';

  @override
  String get chatErrorLabel => 'Erreur !';

  @override
  String get chatSelfTitle => 'Moi';

  @override
  String get chatSenderYou => 'Vous';

  @override
  String get chatInviteAlreadyInRoom => 'Déjà dans cette discussion.';

  @override
  String get chatInviteWrongAccount =>
      'L’invitation ne concerne pas ce compte.';

  @override
  String get chatShareNoText => 'Le message n’a pas de texte à partager.';

  @override
  String get chatShareFallbackSubject => 'Message Axichat';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return 'Partagé depuis $chatTitle';
  }

  @override
  String get chatCalendarNoText =>
      'Le message n’a pas de texte à ajouter au calendrier.';

  @override
  String get chatCalendarUnavailable =>
      'Le calendrier n’est pas disponible pour le moment.';

  @override
  String get chatCopyNoText =>
      'Les messages sélectionnés n’ont pas de texte à copier.';

  @override
  String get chatCopySuccessMessage => 'Copié dans le presse-papiers';

  @override
  String get chatShareSelectedNoText =>
      'Les messages sélectionnés n’ont pas de texte à partager.';

  @override
  String get chatForwardInviteForbidden =>
      'Les invitations ne peuvent pas être transférées.';

  @override
  String get chatForwardedMessageHeader => 'Message transféré';

  @override
  String get chatForwardedFromLabel => 'De';

  @override
  String get chatForwardedDateLabel => 'Date';

  @override
  String get chatForwardedSubjectLabel => 'Objet';

  @override
  String get chatAddToCalendarNoText =>
      'Les messages sélectionnés n\'ont pas de texte à ajouter au calendrier.';

  @override
  String get chatComposerAttachmentWarning =>
      'Les pièces jointes volumineuses sont envoyées séparément à chaque destinataire et peuvent prendre plus de temps.';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'destinataires',
      one: 'destinataire',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return 'L’objet « $subject » n’a pas pu être envoyé à $count $recipientLabel.';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return 'Échec de l’envoi à $count $recipientLabel.';
  }

  @override
  String get chatFanOutRetry => 'Réessayer';

  @override
  String get chatSubjectSemantics => 'Objet de l\'e-mail';

  @override
  String get chatSubjectHint => 'Objet';

  @override
  String get chatCollapseLongEmails => 'Réduire les longs e-mails';

  @override
  String get chatExpandLongEmails => 'Développer les longs e-mails';

  @override
  String get chatAttachmentTooltip => 'Pièces jointes';

  @override
  String get chatImportantMessagesTooltip => 'Messages importants';

  @override
  String get chatPinnedMessagesTooltip => 'Messages épinglés';

  @override
  String get chatPinnedMessagesTitle => 'Messages épinglés';

  @override
  String get chatAddMessageToFolder => 'Ajouter au dossier...';

  @override
  String get chatPinMessage => 'Épingler le message';

  @override
  String get chatUnpinMessage => 'Désépingler le message';

  @override
  String get chatPinMessageUnavailable =>
      'Ce message ne peut pas encore être épinglé.';

  @override
  String get chatMessageAlreadyPinned => 'Déjà épinglé.';

  @override
  String get chatMessagePinned => 'Message épinglé.';

  @override
  String get chatMessageUnpinned => 'Message désépinglé.';

  @override
  String get chatPinnedEmptyState => 'Aucun message épinglé pour le moment.';

  @override
  String get chatPinnedLoadFailure =>
      'Impossible de charger les messages épinglés.';

  @override
  String get chatPinnedMissingMessage => 'Le message épinglé est indisponible.';

  @override
  String get chatPinnedNoticeBanner => 'Nouveau message épinglé';

  @override
  String get importantMessagesEmpty => 'Aucun message important pour le moment';

  @override
  String get chatSendMessageTooltip => 'Envoyer le message';

  @override
  String get chatBlockAction => 'Bloquer';

  @override
  String get chatReactionMore => 'Plus';

  @override
  String get chatQuotedNoContent => '(aucun contenu)';

  @override
  String get chatReplyingTo => 'RÉP. :';

  @override
  String get chatReplyingToComposer => 'Réponse à...';

  @override
  String get chatForwardPrefix => 'TR:';

  @override
  String get chatCancelReply => 'Annuler la réponse';

  @override
  String get chatMessageRetracted => '(retiré)';

  @override
  String get chatMessageEdited => '(modifié)';

  @override
  String get chatGuestAttachmentsDisabled =>
      'Les pièces jointes sont désactivées dans l’aperçu.';

  @override
  String get chatGuestSubtitle => 'Aperçu invité • Stocké localement';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count de plus',
      one: '+1 de plus',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => 'Réduire';

  @override
  String recipientsSemantics(int count, Object state) {
    return 'Destinataires $count, $state';
  }

  @override
  String get recipientsStateCollapsed => 'replié';

  @override
  String get recipientsStateExpanded => 'déplié';

  @override
  String get recipientsHintExpand => 'Appuyer pour déplier';

  @override
  String get recipientsHintCollapse => 'Appuyer pour replier';

  @override
  String get recipientsHeaderTitle => 'Envoyer à...';

  @override
  String get recipientsFallbackLabel => 'Destinataire';

  @override
  String get recipientsAddHint => 'Ajouter...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return 'Retirer $recipient';
  }

  @override
  String get chatGuestScriptWelcome =>
      'Bienvenue sur Axichat : chat, e-mail et calendrier au même endroit.';

  @override
  String get chatGuestScriptExternalQuestion =>
      'C’est propre. Puis-je envoyer des messages à des personnes qui n’utilisent pas Axichat ?';

  @override
  String get chatGuestScriptExternalAnswer =>
      'Oui : envoie des e-mails au format chat vers Gmail, Outlook, Tuta et d’autres. Si vous utilisez tous Axichat, vous bénéficiez aussi des salons de groupe, réactions, accusés de réception, etc.';

  @override
  String get chatGuestScriptOfflineQuestion =>
      'Est-ce que ça marche hors ligne ou en mode invité ?';

  @override
  String get chatGuestScriptOfflineAnswer =>
      'Oui : le mode hors ligne est intégré et le calendrier fonctionne même en mode invité sans compte ni connexion.';

  @override
  String get chatGuestScriptKeepUpQuestion =>
      'Comment ça m’aide à tout suivre ?';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      'Notre calendrier propose une planification explicite, la matrice d’Eisenhower, le glisser-déposer et les rappels pour vous laisser vous concentrer sur l’essentiel.';

  @override
  String get chatGuestScriptBubbleTip =>
      'Appuie sur une bulle de message pour ouvrir des options comme transférer, répondre et réagir.';

  @override
  String get calendarAddTaskTitle => 'Ajouter une tâche';

  @override
  String get calendarTaskNameRequired => 'Nom de la tâche *';

  @override
  String get calendarTaskNameHint => 'Nom de la tâche';

  @override
  String get calendarDescriptionHint => 'Description (optionnel)';

  @override
  String get calendarLocationHint => 'Lieu (optionnel)';

  @override
  String get calendarScheduleLabel => 'Planifier';

  @override
  String get calendarDeadlineLabel => 'Échéance';

  @override
  String get calendarInlineReminderDeadlineRequired =>
      'Choisissez une date et une heure d’échéance.';

  @override
  String get calendarRepeatLabel => 'Répéter';

  @override
  String get calendarCancel => 'Annuler';

  @override
  String get calendarAddTaskAction => 'Ajouter une tâche';

  @override
  String get calendarSelectionMode => 'Mode sélection';

  @override
  String get calendarExit => 'Quitter';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tâches sélectionnées',
      one: '# tâche sélectionnée',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => 'Opérations';

  @override
  String get calendarSetPriority => 'Définir la priorité';

  @override
  String get calendarClearSelection => 'Effacer la sélection';

  @override
  String get calendarExportSelected => 'Exporter la sélection';

  @override
  String get calendarDeleteSelected => 'Supprimer la sélection';

  @override
  String get calendarBatchEdit => 'Édition en lot';

  @override
  String get calendarBatchTitle => 'Titre';

  @override
  String get calendarBatchTitleHint =>
      'Définir le titre des tâches sélectionnées';

  @override
  String get calendarBatchDescription => 'Détails';

  @override
  String get calendarBatchDescriptionHint =>
      'Définir la description (laisser vide pour effacer)';

  @override
  String get calendarBatchLocation => 'Lieu';

  @override
  String get calendarBatchLocationHint =>
      'Définir le lieu (laisser vide pour effacer)';

  @override
  String get calendarApplyChanges => 'Appliquer les modifications';

  @override
  String get calendarAdjustTime => 'Ajuster l’heure';

  @override
  String get calendarSelectionRequired =>
      'Sélectionnez des tâches avant d’appliquer des modifications.';

  @override
  String get calendarSelectionNone =>
      'Sélectionnez d’abord des tâches à exporter.';

  @override
  String get calendarSelectionChangesApplied =>
      'Modifications appliquées aux tâches sélectionnées.';

  @override
  String get calendarSelectionNoPending => 'Aucune modification en attente.';

  @override
  String get calendarSelectionTitleBlank => 'Le titre ne peut pas être vide.';

  @override
  String get calendarSelectionUnsavedChangesTitle =>
      'Modifications de sélection en attente';

  @override
  String get calendarSelectionUnsavedChangesMessage =>
      'Appliquer les modifications avant de quitter le mode sélection ?';

  @override
  String get calendarSelectionDiscardChanges => 'Ignorer';

  @override
  String get calendarExportReady => 'Export enregistré.';

  @override
  String calendarExportFailed(Object error) {
    return 'Échec de l’export des tâches sélectionnées : $error';
  }

  @override
  String get commonBack => 'Retour';

  @override
  String get commonGoBack => 'Revenir';

  @override
  String get authVerifyPasswordAction => 'Vérifier le mot de passe';

  @override
  String get emailEncryptionEnableAction => 'Activer le chiffrement';

  @override
  String get emailEncryptionChooseKeyAction =>
      'Choisir la configuration de clé';

  @override
  String get composeTitle => 'Composer';

  @override
  String get draftComposeMessage => 'Composer un message';

  @override
  String get draftCompose => 'Composer';

  @override
  String get draftNewMessage => 'Nouveau message';

  @override
  String get draftRestore => 'Restaurer';

  @override
  String get draftRestoreAction => 'Restaurer depuis le brouillon';

  @override
  String get draftForwardConvertAction => 'Modifier en texte brut';

  @override
  String get draftForwardRemoveText => 'Retirer le texte transféré';

  @override
  String get draftMinimize => 'Réduire';

  @override
  String get draftUndo => 'Annuler';

  @override
  String get draftRedo => 'Rétablir';

  @override
  String get draftExpand => 'Agrandir';

  @override
  String get draftExitFullscreen => 'Quitter le plein écran';

  @override
  String get draftCloseComposer => 'Fermer l\'éditeur';

  @override
  String get draftsEmpty => 'Aucun brouillon pour le moment';

  @override
  String get draftsEmptyWithAttachments => 'Aucun brouillon avec pièce jointe';

  @override
  String get draftsDeleteConfirm => 'Supprimer le brouillon ?';

  @override
  String get draftNoSubject => '(pas d’objet)';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count destinataires',
      one: '1 destinataire',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => 'Création de votre compte…';

  @override
  String get authSecuringLogin => 'Sécurisation de votre connexion…';

  @override
  String get authLoggingIn => 'Connexion…';

  @override
  String get authCancelLogin => 'Annuler la connexion';

  @override
  String get authToggleSignup => 'Nouveau ? Inscription';

  @override
  String get authToggleLogin => 'Déjà inscrit ? Connectez-vous';

  @override
  String get authGuestCalendarCta => 'Essayer le calendrier (mode invité)';

  @override
  String get authLogin => 'Se connecter';

  @override
  String get authRememberMeLabel => 'Se souvenir de moi sur cet appareil';

  @override
  String get authSignUp => 'S’inscrire';

  @override
  String get authToggleSelected => 'Sélection actuelle';

  @override
  String authToggleSelectHint(Object label) {
    return 'Activer pour sélectionner $label';
  }

  @override
  String get authUsername => 'Nom d’utilisateur';

  @override
  String get authUsernameRequired => 'Saisissez un nom d’utilisateur';

  @override
  String get authUsernameRules =>
      'Utilisez 4 à 20 caractères. Commencez par une lettre minuscule (a–z), puis utilisez des minuscules, des chiffres (0–9), des points, des traits de soulignement ou des traits d’union.';

  @override
  String get authUsernameCaseInsensitive => 'Utilisez des lettres minuscules.';

  @override
  String get authPassword => 'Mot de passe';

  @override
  String get authPasswordConfirm => 'Confirmer le mot de passe';

  @override
  String get authPasswordRequired => 'Saisissez un mot de passe';

  @override
  String authPasswordMaxLength(Object max) {
    return 'Doit contenir $max caractères ou moins';
  }

  @override
  String get authPasswordsMismatch => 'Les mots de passe ne correspondent pas';

  @override
  String get authPasswordPending =>
      'Vérification de la sécurité du mot de passe';

  @override
  String get authPasswordStrength => 'Robustesse du mot de passe';

  @override
  String get authPasswordBreached =>
      'Ce mot de passe est apparu dans une fuite de données.';

  @override
  String get authPasswordSafetyUnavailable =>
      'Impossible de vérifier la sécurité du mot de passe.';

  @override
  String get authPasswordStrengthNone => 'Aucune';

  @override
  String get authPasswordStrengthWeak => 'Faible';

  @override
  String get authPasswordStrengthMedium => 'Moyenne';

  @override
  String get authPasswordStrengthStronger => 'Plus fort';

  @override
  String get authPasswordRiskAcknowledgement => 'Je comprends le risque';

  @override
  String get authPasswordRiskError =>
      'Cochez la case ci-dessus pour continuer.';

  @override
  String get authPasswordRiskAllowBreach =>
      'Autoriser ce mot de passe même s’il est apparu dans une fuite.';

  @override
  String get authPasswordRiskAllowWeak =>
      'Autoriser ce mot de passe bien qu’il soit jugé faible.';

  @override
  String get authPasswordRiskAllowUnavailable =>
      'Autoriser ce mot de passe même si son statut de fuite n’a pas pu être vérifié.';

  @override
  String get authSignupPending => 'En attente de l’inscription';

  @override
  String get authLoginPending => 'En attente de connexion';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      'Bienvenue dans la prochaine évolution de la messagerie et de l’e-mail.\n\nAxichat est encore sous le radar, donc les limites de stockage sont actuellement faibles et les messages ne sont conservés sur le serveur que pendant 31 jours. Les limites seront augmentées avec le temps. Signale les bugs sur https://github.com/axichat/axichat/issues.\n\nDe nombreuses fonctions sont disponibles en touchant les bulles de message. Touche celle-ci.\n\nPour une réception fiable des messages, nous recommandons d’activer les notifications en arrière-plan via l’écran Paramètres.';

  @override
  String get signupTitle => 'S’inscrire';

  @override
  String get signupAccountChoiceTitle => 'Créer un compte';

  @override
  String get signupAccountChoiceDescription =>
      'Créez votre compte axi.im sur axi.chat, puis revenez ici pour vous connecter.';

  @override
  String get signupCreateOnWebsite => 'Créer un compte sur axi.chat';

  @override
  String get signupUseAnotherServer => 'Utiliser un autre serveur';

  @override
  String get signupStepUsername => 'Choisir un nom d’utilisateur';

  @override
  String get signupStepPassword => 'Créer un mot de passe';

  @override
  String get signupStepCaptcha => 'Vérifier le captcha';

  @override
  String get signupStepSetup => 'Configuration';

  @override
  String signupErrorPrefix(Object message) {
    return 'Erreur : $message';
  }

  @override
  String get signupChooseServer => 'Choisir un serveur';

  @override
  String get signupCustomEndpointRequired =>
      'Choisissez un serveur pour continuer.';

  @override
  String get signupRegisterPrefix => 'Créez votre compte axi.im sur ';

  @override
  String get signupRegisterFormSuffix =>
      ', puis connectez-vous ici. Ou choisissez un serveur personnalisé.';

  @override
  String get signupCustomServerDomainRequired =>
      'Saisissez le domaine d’un serveur personnalisé.';

  @override
  String get authCustomServerTrailingDot =>
      'Supprimez le point à la fin du domaine du serveur.';

  @override
  String get signupCaptchaUnavailable => 'Captcha indisponible';

  @override
  String get signupCaptchaChallenge => 'Défi captcha';

  @override
  String get signupCaptchaFailed =>
      'Échec du chargement du captcha. Réessayez après avoir rechargé.';

  @override
  String get signupCaptchaLoading => 'Chargement du captcha';

  @override
  String get signupCaptchaInstructions =>
      'Saisissez les caractères affichés dans cette image captcha.';

  @override
  String get signupCaptchaReload => 'Recharger le captcha';

  @override
  String get signupCaptchaReloadHint =>
      'Obtenez une nouvelle image captcha si celle-ci est illisible.';

  @override
  String get signupCaptchaPlaceholder => 'Saisissez le texte ci-dessus';

  @override
  String get signupCaptchaValidation => 'Saisissez le texte de l’image';

  @override
  String get signupContinue => 'Continuer';

  @override
  String get signupProgressLabel => 'Progression de l’inscription';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return 'Étape $current sur $total : $currentLabel. $percent % terminé.';
  }

  @override
  String get signupProgressSection => 'Configuration du compte';

  @override
  String get signupPasswordStrength => 'Robustesse du mot de passe';

  @override
  String get signupPasswordBreached =>
      'Ce mot de passe figure dans une base de données piratée.';

  @override
  String get signupStrengthNone => 'Aucune';

  @override
  String get signupStrengthWeak => 'Faible';

  @override
  String get signupStrengthMedium => 'Moyenne';

  @override
  String get signupStrengthStronger => 'Plus fort';

  @override
  String get signupRiskAcknowledgement => 'Je comprends le risque';

  @override
  String get signupRiskError => 'Cochez la case ci-dessus pour continuer.';

  @override
  String get signupRiskAllowBreach =>
      'Autoriser ce mot de passe même s’il est apparu dans une fuite.';

  @override
  String get signupRiskAllowWeak =>
      'Autoriser ce mot de passe bien qu’il soit jugé faible.';

  @override
  String get signupCaptchaErrorMessage =>
      'Impossible de charger le captcha.\nAppuyez sur actualiser pour réessayer.';

  @override
  String get signupAvatarRenderError => 'Impossible de générer cet avatar.';

  @override
  String get signupAvatarLoadError => 'Impossible de charger cet avatar.';

  @override
  String get signupAvatarReadError => 'Impossible de lire cette image.';

  @override
  String get signupAvatarOpenError => 'Impossible d’ouvrir ce fichier.';

  @override
  String get signupAvatarInvalidImage =>
      'Ce fichier n’est pas une image valide.';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return 'L’avatar doit faire moins de $kilobytes Ko.';
  }

  @override
  String get signupAvatarProcessError => 'Impossible de traiter cette image.';

  @override
  String get signupAvatarEdit => 'Modifier l’avatar';

  @override
  String get signupAvatarUploadImage => 'Importer une image';

  @override
  String get signupAvatarUpload => 'Importer';

  @override
  String get signupAvatarShuffle => 'Mélanger un avatar par défaut';

  @override
  String get signupAvatarMenuDescription =>
      'Nous publierons l’avatar quand votre compte XMPP sera créé.';

  @override
  String get avatarSaveAvatar => 'Enregistrer l’avatar';

  @override
  String get avatarUseThis => 'Définir l’avatar';

  @override
  String get signupAvatarBackgroundColor => 'Couleur d’arrière-plan';

  @override
  String get signupAvatarDefaultsTitle => 'Avatars par défaut';

  @override
  String get signupAvatarCategoryAbstract => 'Abstrait';

  @override
  String get signupAvatarCategoryScience => 'Sciences';

  @override
  String get signupAvatarCategorySports => 'Sport';

  @override
  String get signupAvatarCategoryMusic => 'Musique';

  @override
  String get notificationsRestartTitle =>
      'Redémarrez l’app pour activer les notifications';

  @override
  String get notificationsRestartSubtitle =>
      'Les autorisations sont activées. Fermez puis rouvrez Axichat pour recevoir des messages en arrière-plan.';

  @override
  String get notificationsMessageToggle => 'Notifications en arrière-plan';

  @override
  String get notificationsPermissionEnabled =>
      'Les notifications sont autorisées sur cet appareil.';

  @override
  String get notificationsPermissionDisabled =>
      'Les notifications ne sont pas autorisées sur cet appareil.';

  @override
  String get notificationsPermissionEnable => 'Activer les notifications';

  @override
  String get notificationsPermissionSettings =>
      'Ouvrir les paramètres de notification';

  @override
  String get notificationsPermissionFailed =>
      'Impossible de mettre à jour l’autorisation des notifications. Réessayez.';

  @override
  String get notificationsRequiresRestart =>
      'Continuez à recevoir des messages quand Axichat est en arrière-plan.';

  @override
  String get notificationsDialogTitle =>
      'Activer les notifications de messages';

  @override
  String get notificationsDialogIgnore => 'Pas maintenant';

  @override
  String get notificationsDialogContinue => 'Activer les notifications';

  @override
  String get notificationsDialogDescription =>
      'Continuez à recevoir des messages quand Axichat est en arrière-plan. Vous pourrez mettre des discussions en sourdine plus tard.';

  @override
  String get calendarAdjustStartMinus => 'Début -15 min';

  @override
  String get calendarAdjustStartPlus => 'Début +15 min';

  @override
  String get calendarAdjustEndMinus => 'Fin -15 min';

  @override
  String get calendarAdjustEndPlus => 'Fin +15 min';

  @override
  String get calendarCopyToClipboardAction => 'Copier dans le presse-papiers';

  @override
  String calendarCopyLocation(Object location) {
    return 'Lieu : $location';
  }

  @override
  String get calendarTaskCopied => 'Tâche copiée';

  @override
  String get calendarTaskCopiedPasteInstructionPointer =>
      'Tâche copiée. Faites un clic droit sur une cellule du calendrier pour la coller.';

  @override
  String get calendarTaskCopiedPasteInstructionTouch =>
      'Tâche copiée. Appuyez longuement sur une cellule du calendrier pour la coller.';

  @override
  String get calendarTaskCopiedClipboard =>
      'Tâche copiée dans le presse-papiers';

  @override
  String get calendarCopyTask => 'Copier la tâche';

  @override
  String get calendarDeleteTask => 'Supprimer la tâche';

  @override
  String get calendarSelectionNoneShort => 'Aucune tâche sélectionnée.';

  @override
  String get calendarSelectionMixedRecurrence =>
      'Les tâches ont des réglages de récurrence différents. Les mises à jour s\'appliqueront à toutes les tâches sélectionnées.';

  @override
  String get calendarSelectionNoTasksHint =>
      'Aucune tâche sélectionnée. Utilisez l\'option Sélectionner dans le calendrier pour choisir des tâches à modifier.';

  @override
  String get calendarSelectionRemove => 'Retirer de la sélection';

  @override
  String get calendarAdvancedLabel => 'Avancé';

  @override
  String get calendarTaskDetailsSection => 'Détails';

  @override
  String get calendarTaskSortTooltip => 'Trier les tâches';

  @override
  String get calendarTaskSortManual => 'Manuel';

  @override
  String get calendarTaskOrderSaveFailed =>
      'Impossible d’enregistrer l’ordre des tâches.';

  @override
  String get calendarReminderOrderSaveFailed =>
      'Impossible d’enregistrer l’ordre des rappels.';

  @override
  String get calendarTaskSortDateAdded => 'Date d\'ajout';

  @override
  String get calendarTaskSortImportance => 'Importance';

  @override
  String get calendarUnscheduledTitle => 'Tâches non planifiées';

  @override
  String get calendarUnscheduledEmptyLabel => 'Aucune tâche non planifiée';

  @override
  String get calendarUnscheduledEmptyHint =>
      'Les tâches que vous ajoutez apparaîtront ici';

  @override
  String get calendarRemindersTitle => 'Rappels';

  @override
  String get calendarRemindersEmptyLabel => 'Pas encore de rappels';

  @override
  String get calendarRemindersEmptyHint =>
      'Ajoutez une échéance pour créer un rappel';

  @override
  String get calendarNothingHere => 'Rien ici pour l\'instant';

  @override
  String get calendarTaskNotFound => 'Tache introuvable';

  @override
  String get calendarDayEventsTitle => 'Événements du jour';

  @override
  String get calendarDayEventsEmpty =>
      'Aucun evenement de jour pour cette date';

  @override
  String get calendarMonthEmpty => 'Aucun événement ni réunion ce mois-ci';

  @override
  String get calendarMonthAgendaTitle =>
      'Réunions et événements sur toute la journée';

  @override
  String get calendarMonthAgendaDescription =>
      'Ouvrez la vue journalière pour voir les tâches planifiées.';

  @override
  String get calendarDayEventsAdd => 'Ajouter un événement du jour';

  @override
  String get accessibilityNewContactLabel => 'Adresse du contact';

  @override
  String get accessibilityNewContactHint => 'quelquun@exemple.com';

  @override
  String get accessibilityStartChat => 'Démarrer le chat';

  @override
  String get accessibilityStartChatHint =>
      'Envoyez cette adresse pour démarrer une conversation.';

  @override
  String get accessibilityMessagesEmpty => 'Aucun message pour le moment';

  @override
  String get accessibilityMessageNoContent => 'Aucun contenu de message';

  @override
  String get accessibilityActionsTitle => 'Commandes';

  @override
  String get accessibilityReadNewMessages => 'Lire les nouveaux messages';

  @override
  String get accessibilityUnreadSummaryDescription =>
      'Se concentrer sur les conversations non lues';

  @override
  String get accessibilityStartNewChat => 'Démarrer une nouvelle discussion';

  @override
  String get accessibilityStartNewChatDescription =>
      'Choisissez un contact ou saisissez une adresse';

  @override
  String get accessibilityInvitesTitle => 'Invitations';

  @override
  String get accessibilityPendingInvites => 'Invitations en attente';

  @override
  String get accessibilityAcceptInvite => 'Accepter l\'invitation';

  @override
  String get accessibilityInviteAccepted => 'Invitation acceptée';

  @override
  String get accessibilityInviteDismissed => 'Invitation refusée';

  @override
  String get accessibilityInviteUpdateFailed =>
      'Impossible de mettre à jour l\'invitation';

  @override
  String get accessibilityUnreadEmpty => 'Aucune conversation non lue';

  @override
  String get accessibilityInvitesEmpty => 'Aucune invitation en attente';

  @override
  String get accessibilityMessagesTitle => 'Liste des messages';

  @override
  String get accessibilityNoConversationSelected =>
      'Aucune conversation sélectionnée';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return 'Messages avec $name';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender à $timestamp : $body';
  }

  @override
  String get accessibilityMessageSent => 'Message envoyé.';

  @override
  String get accessibilityDiscardWarning =>
      'Quittez de nouveau pour supprimer les modifications non enregistrées.';

  @override
  String get accessibilityDraftLoaded =>
      'Brouillon chargé. Appuyez sur Échap pour quitter ou sur Enregistrer pour conserver vos modifications.';

  @override
  String accessibilityDraftLabel(Object id) {
    return 'Brouillon $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return 'Brouillon pour $recipients';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return 'Nouveau message de $sender à $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return 'Pièce jointe : $filename';
  }

  @override
  String get accessibilityAttachmentGeneric => 'Pièce jointe';

  @override
  String get accessibilityUploadAvailable => 'Téléversement disponible';

  @override
  String get accessibilityUnknownContact => 'Contact inconnu';

  @override
  String get accessibilityChooseContact => 'Choisir un contact';

  @override
  String get accessibilityUnreadConversations => 'Conversations non lues';

  @override
  String get accessibilityStartNewAddress => 'Saisir une nouvelle adresse';

  @override
  String accessibilityConversationWith(Object name) {
    return 'Conversation avec $name';
  }

  @override
  String get accessibilityConversationLabel => 'Discussion';

  @override
  String get accessibilityDialogLabel => 'Dialogue d’accessibilité';

  @override
  String get accessibilityDialogHint =>
      'Appuyez sur Tab pour voir les raccourcis, utilisez les flèches dans les listes, Maj + flèches pour changer de groupe, ou Échap pour quitter.';

  @override
  String get accessibilityNoActionsAvailable =>
      'Aucune action disponible pour le moment';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return 'Étape $position sur $total : $label. Activez pour passer à cette étape.';
  }

  @override
  String get accessibilityShortcutOpenMenu => 'Ouvrir le menu';

  @override
  String get accessibilityShortcutBack => 'Reculer d\'une étape ou fermer';

  @override
  String get accessibilityShortcutNextFocus => 'Cible suivante';

  @override
  String get accessibilityShortcutPreviousFocus => 'Cible précédente';

  @override
  String get accessibilityShortcutActivateItem => 'Activer l’élément';

  @override
  String get accessibilityShortcutNextItem => 'Élément suivant';

  @override
  String get accessibilityShortcutPreviousItem => 'Élément précédent';

  @override
  String get accessibilityShortcutNextGroup => 'Groupe suivant';

  @override
  String get accessibilityShortcutPreviousGroup => 'Groupe précédent';

  @override
  String get accessibilityShortcutFirstItem => 'Premier élément';

  @override
  String get accessibilityShortcutLastItem => 'Dernier élément';

  @override
  String get shortcutEnableTitle => 'Activer les raccourcis clavier ?';

  @override
  String get shortcutEnableDescription =>
      'Activez les raccourcis sur cet appareil et lancez la commande maintenant. Vous pouvez les modifier dans les paramètres.';

  @override
  String get shortcutEnable => 'Activer';

  @override
  String get shortcutKeepOff => 'Laisser désactivés';

  @override
  String get shortcutRestore => 'Rétablir les valeurs par défaut';

  @override
  String get shortcutUnassigned => 'Non attribué';

  @override
  String get shortcutRecord =>
      'Appuyez sur une combinaison de touches. Échap pour annuler.';

  @override
  String get shortcutReserved =>
      'Choisissez une autre combinaison avec Ctrl ou ⌘ et une lettre ou un chiffre.';

  @override
  String get shortcutDuplicate => 'Ce raccourci est déjà utilisé.';

  @override
  String get shortcutNavigation => 'Navigation au clavier';

  @override
  String get shortcutZoomReset => 'Réinitialiser le zoom';

  @override
  String get accessibilityKeyboardShortcutsTitle => 'Raccourcis clavier';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return 'Raccourci clavier : $description';
  }

  @override
  String get accessibilityTextFieldHint =>
      'Saisissez du texte. Utilisez Tab pour avancer ou Échap pour revenir ou fermer le menu.';

  @override
  String get accessibilityLoadingLabel => 'Chargement';

  @override
  String get accessibilityComposerPlaceholder => 'Saisir un message';

  @override
  String accessibilityRecipientLabel(Object name) {
    return 'Destinataire $name';
  }

  @override
  String get accessibilityRecipientRemoveHint =>
      'Appuyez sur Retour arrière ou Suppr pour retirer';

  @override
  String get accessibilityMessageActionsLabel => 'Actions du message';

  @override
  String get accessibilityMessageActionsHint =>
      'Enregistrer comme brouillon ou envoyer ce message';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return 'Message $position sur $total';
  }

  @override
  String get accessibilityNoMessages => 'Aucun message';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return 'De $sender à $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return 'De $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      'Utilisez les flèches pour naviguer entre les messages. Maj + flèches change de groupe. Appuyez sur Échap pour quitter.';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return 'Section $section avec $count éléments';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return 'Liste d’actions avec $count éléments';
  }

  @override
  String get accessibilityActionListHint =>
      'Utilisez les flèches pour vous déplacer, Maj + flèches pour changer de groupe, Début/Fin pour sauter, Entrée pour activer, Échap pour quitter.';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return 'Élément $position sur $total dans $section';
  }

  @override
  String get accessibilityActionReadOnlyHint =>
      'Utilisez les flèches pour parcourir la liste';

  @override
  String get accessibilityActionActivateHint =>
      'Appuyez sur Entrée pour activer';

  @override
  String get accessibilityDismissHighlight => 'Ignorer la mise en avant';

  @override
  String get accessibilityNeedsAttention => 'Nécessite une attention';

  @override
  String get profileJumpToTop => 'Retour en haut';

  @override
  String get settingsWebsiteLabel => 'Site web';

  @override
  String get settingsDonateLabel => 'Faire un don';

  @override
  String get settingsSupportAxichat => 'Soutenir Axichat';

  @override
  String get settingsDonationDescription =>
      'Les dons aident à maintenir Axichat et à faire fonctionner ses serveurs.';

  @override
  String get settingsDonationDonated => 'J’ai fait un don';

  @override
  String get settingsDonationThanks => 'Merci de soutenir Axichat !';

  @override
  String get settingsDonationHidden =>
      'Vous pouvez toujours faire un don sur le site d’Axichat ou dans Paramètres → À propos → Faire un don.';

  @override
  String get profileFeedbackPromptTitle => 'Aidez-nous à améliorer Axichat';

  @override
  String get profileFeedbackReadAll => 'Nous lisons tous les commentaires.';

  @override
  String get profileFeedbackIssueQuestion =>
      'Y a-t-il quelque chose d’agaçant ou qui ne fonctionne pas dans Axichat ?';

  @override
  String get profileFeedbackFeatureQuestion =>
      'Y a-t-il des fonctionnalités que vous aimeriez voir ajoutées ?';

  @override
  String get profileFeedbackAction => 'Commentaires';

  @override
  String get profileFeedbackAlreadyResponded => 'Déjà répondu';

  @override
  String get profileFeedbackHide => 'Masquer';

  @override
  String get profileFeedbackDontAskAgain => 'Ne plus demander';

  @override
  String get profileFeedbackAnswerPlaceholder => 'Écrivez vos commentaires';

  @override
  String get profileFeedbackAnswerRequired =>
      'Répondez à au moins une question avant d’envoyer.';

  @override
  String get profileFeedbackEmailSubject => 'Commentaires sur Axichat';

  @override
  String get profileFeedbackThankYou =>
      'Merci de nous aider à améliorer Axichat !';

  @override
  String get profileFeedbackSendFailed =>
      'Impossible d’envoyer vos commentaires.';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      'Ceci est votre identifiant Jabber. Composé de votre nom d’utilisateur et de votre domaine, il constitue une adresse unique sur le réseau XMPP.';

  @override
  String get profileResourceDescription =>
      'Ceci est votre ressource XMPP. Chaque appareil a la sienne, c’est pourquoi votre téléphone peut avoir une présence différente de celle de votre ordinateur.';

  @override
  String get profileStatusPlaceholder => 'Message d’état';

  @override
  String get profileArchives => 'Voir les archives';

  @override
  String get profileEditAvatar => 'Modifier l’avatar';

  @override
  String get profileLinkedEmailAccounts => 'Comptes e-mail';

  @override
  String get externalEmailAccountsTitle => 'Comptes de messagerie connectés';

  @override
  String get externalEmailAccountsDescription =>
      'Lisez et gérez vos e-mails existants dans Axichat.';

  @override
  String get externalEmailAccountsDeviceNotice =>
      'Connectez chaque compte séparément sur chaque appareil utilisé.';

  @override
  String get externalEmailAccountsEmpty =>
      'Aucun compte de messagerie externe n’est connecté sur cet appareil.';

  @override
  String get externalEmailAccountAdd => 'Connecter un compte de messagerie';

  @override
  String get externalEmailAccountUpdatePassword =>
      'Modifier les paramètres du compte';

  @override
  String get externalEmailAccountAddressLabel => 'Adresse e-mail';

  @override
  String get externalEmailAccountAppPasswordLabel =>
      'Mot de passe d’application';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      'Créez un mot de passe d’application dans les paramètres de sécurité de votre fournisseur de messagerie. Le mot de passe habituel de votre compte peut ne pas fonctionner.';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      'Pour Gmail, activez la validation en deux étapes et créez un mot de passe d’application de 16 caractères pour Axichat dans les paramètres de sécurité de votre compte Google.';

  @override
  String get externalEmailAccountStatusConnected => 'Connecté';

  @override
  String get externalEmailAccountStatusAuthenticationRequired =>
      'Connexion requise';

  @override
  String get externalEmailAccountRemoveTitle =>
      'Retirer le compte de messagerie de cet appareil ?';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat cessera de se connecter à $account sur cet appareil. Les e-mails déjà importés dans Axichat resteront dans votre historique local. La boîte chez le fournisseur et les connexions sur vos autres appareils resteront inchangées.';
  }

  @override
  String get externalEmailAccountInvalidAddress =>
      'Saisissez une adresse e-mail valide.';

  @override
  String get externalEmailAccountMissingPassword =>
      'Saisissez le mot de passe exigé par votre fournisseur.';

  @override
  String get externalEmailAccountDuplicate =>
      'Ce compte de messagerie est déjà connecté sur cet appareil.';

  @override
  String get externalEmailAccountPrincipalAddress =>
      'Connectez un compte autre que votre compte Axichat principal.';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      'Le fournisseur a refusé la connexion. Vérifiez votre identifiant, votre mot de passe et les instructions de configuration.';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat n’a pas pu configurer ce compte de messagerie. Vérifiez les paramètres du fournisseur, puis réessayez.';

  @override
  String get externalEmailAccountUnavailable =>
      'La connexion de comptes de messagerie externes est actuellement indisponible.';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return 'Reçu à l’adresse $mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return 'Reçu à l’adresse $mailbox · Réponse depuis $sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return 'Reçu via $mailbox';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      'L’envoi depuis cette boîte mail est actuellement indisponible. Vous pouvez utiliser votre compte principal dans une discussion séparée.';

  @override
  String get chatExternalMailboxUpgrade => 'Passer à une offre supérieure';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return 'Messages envoyés uniquement · Connectez $mailbox sur cet appareil pour recevoir les e-mails entrants et accéder à l’historique.';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return 'Les e-mails reçus à l’adresse $mailbox sont en lecture seule avec cette offre.';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return 'Répondre depuis $principal';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return 'Reconnectez $sender pour envoyer ce brouillon, ou passez à $principal.';
  }

  @override
  String get profileBlocklistTitle => 'Liste de blocage';

  @override
  String get profileChangePassword => 'Changer le mot de passe';

  @override
  String get profileDeleteAccount => 'Supprimer le compte';

  @override
  String profileExportActionLabel(Object label) {
    return 'Exporter $label';
  }

  @override
  String get profileExportXmppMessagesLabel => 'Messages XMPP';

  @override
  String get profileExportXmppContactsLabel => 'Contacts XMPP';

  @override
  String get profileExportEmailMessagesLabel => 'E-mails (.eml)';

  @override
  String get profileExportEmailContactsLabel => 'Contacts e-mail';

  @override
  String profileExportShareText(Object label) {
    return 'Export Axichat : $label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Export Axichat $label';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return 'Export $label enregistré.';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return 'Aucun $label à exporter.';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return 'Impossible d’exporter $label.';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return 'L’export $label est trop volumineux pour être enregistré sur cet appareil.';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return 'Export $label enregistré avec des avertissements. Certains contenus e-mail ou pièces jointes n\'ont pas été inclus; consultez warnings.txt dans le ZIP.';
  }

  @override
  String get profileMessageExportWarningTitle => 'Exporter les messages';

  @override
  String get profileMessageExportWarningMessage =>
      'Les exports de messages ne sont pas chiffrés et peuvent être lus par d\'autres apps ou services cloud.';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return 'Le partage n’est pas disponible sur cette plateforme. Export $label enregistré dans $path.';
  }

  @override
  String get profileExportCopyPathAction => 'Copier le chemin';

  @override
  String get profileExportPathCopiedMessage =>
      'Chemin d’export copié dans le presse-papiers.';

  @override
  String get profileExportFormatTitle => 'Choisir le format d’export';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle =>
      'Compatible avec la plupart des carnets d’adresses.';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle => 'Fiches de contact standard.';

  @override
  String get profileExportCsvHeaderName => 'Nom';

  @override
  String get profileExportCsvHeaderAddress => 'Adresse';

  @override
  String get profileExportContactsFilenameFallback => 'carnet_adresses';

  @override
  String get termsAcceptLabel => 'J’accepte les conditions générales';

  @override
  String get termsAgreementPrefix => 'Vous acceptez nos ';

  @override
  String get termsAgreementTerms => 'conditions';

  @override
  String get termsAgreementAnd => ' et ';

  @override
  String get termsAgreementPrivacy => 'confidentialité';

  @override
  String get termsAgreementError =>
      'Vous devez accepter les conditions générales';

  @override
  String get commonContinue => 'Continuer';

  @override
  String get commonDelete => 'Supprimer';

  @override
  String get commonSave => 'Enregistrer';

  @override
  String get commonRetry => 'Réessayer';

  @override
  String get commonRemove => 'Retirer';

  @override
  String get commonSend => 'Envoyer';

  @override
  String get commonDismiss => 'Ignorer';

  @override
  String get settingsButtonLabel => 'Paramètres';

  @override
  String get settingsSectionAccount => 'Compte';

  @override
  String get settingsSectionData => 'Données';

  @override
  String get settingsSectionImportant => 'Essentiel';

  @override
  String get settingsSectionAppearance => 'Apparence';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionSecurity => 'Sécurité';

  @override
  String get settingsSyncStatusNotSynced => 'Non synchronisé';

  @override
  String get settingsSaveStatusNotSaved => 'Non enregistré';

  @override
  String get settingsSyncStatusDeviceOnly => 'Cet appareil uniquement';

  @override
  String get settingsSyncStatusSyncing => 'Synchronisation';

  @override
  String settingsOverridesList(Object chats) {
    return 'Discussions avec un réglage différent : $chats';
  }

  @override
  String get settingsOverridesResetAll =>
      'Réinitialiser les exceptions des discussions';

  @override
  String get settingsSyncFailureMessage =>
      'Réglage enregistré localement, mais la synchronisation a échoué.';

  @override
  String get settingsLanguage => 'Langue';

  @override
  String get settingsThemeMode => 'Mode du thème';

  @override
  String get settingsThemeModeSystem => 'Système';

  @override
  String get settingsThemeModeLight => 'Clair';

  @override
  String get settingsThemeModeDark => 'Sombre';

  @override
  String get settingsColorScheme => 'Palette de couleurs';

  @override
  String get settingsAppIcon => 'Icône de l’application';

  @override
  String get settingsAppIconWhiteOnBlack => 'Blanc sur noir';

  @override
  String get settingsAppIconBlackOnWhite => 'Noir sur blanc';

  @override
  String get settingsAppIconChangeFailure =>
      'Impossible de modifier l’icône de l’application.';

  @override
  String get settingsMessageAlignment => 'Alignement des messages';

  @override
  String get settingsMessageAlignmentAlternating => 'À gauche et à droite';

  @override
  String get settingsMessageAlignmentLeft => 'Tous à gauche';

  @override
  String get settingsMessageTextSize => 'Taille du texte des messages';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => 'Avatars colorés';

  @override
  String get settingsColorfulAvatarsDescription =>
      'Génère des couleurs de fond différentes pour chaque avatar.';

  @override
  String get settingsLowMotion => 'Réduire les mouvements';

  @override
  String get settingsLowMotionDescription =>
      'Met en pause les animations décoratives et respecte le réglage du système.';

  @override
  String get settingsSyncNotices =>
      'Indicateurs de progression en bas à gauche';

  @override
  String get settingsSyncNoticesDescription =>
      'État de la synchronisation en arrière-plan. Les indications de chiffrement et d’actions restent visibles.';

  @override
  String get settingsSyncNoticesAll => 'Tout afficher';

  @override
  String get settingsSyncNoticesErrors => 'Erreurs uniquement';

  @override
  String get settingsSyncNoticesHidden => 'Tout masquer';

  @override
  String get settingsSectionChats => 'Préférences de chat';

  @override
  String get settingsSectionEmail => 'Préférences e-mail';

  @override
  String get settingsSectionAbout => 'À propos';

  @override
  String get settingsAboutAxichat => 'À propos d’Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\nCe programme est un logiciel libre : vous pouvez le redistribuer et/ou le modifier selon les termes de la Licence Publique Générale Affero GNU publiée par la Free Software Foundation, soit la version 3 de la Licence, soit (à votre choix) toute version ultérieure.\n\nCe programme est distribué dans l’espoir qu’il sera utile, mais SANS AUCUNE GARANTIE ; sans même la garantie implicite de QUALITÉ MARCHANDE ou d’ADÉQUATION À UN USAGE PARTICULIER. Consultez la Licence Publique Générale Affero GNU pour plus de détails.\n\nVous devriez avoir reçu une copie de la Licence Publique Générale Affero GNU avec ce programme. Sinon, consultez <https://www.gnu.org/licenses/>.';

  @override
  String get settingsTermsLabel => 'Conditions';

  @override
  String get settingsPrivacyLabel => 'Confidentialité';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications => 'Couper toutes les notifications';

  @override
  String get settingsMuteAllNotificationsDescription =>
      'Désactiver les notifications de chat et d’e-mail sur cet appareil.';

  @override
  String get settingsMuteChatNotifications =>
      'Couper les notifications de chat';

  @override
  String get settingsMuteChatNotificationsDescription =>
      'Arrête de recevoir les notifications de messages de chat sur cet appareil.';

  @override
  String get settingsMuteEmailNotifications =>
      'Couper les notifications e-mail';

  @override
  String get settingsMuteEmailNotificationsDescription =>
      'Arrête de recevoir les notifications de messages e-mail sur cet appareil.';

  @override
  String get settingsMuteNotifications => 'Couper les notifications';

  @override
  String get settingsMuteNotificationsDescription =>
      'Arrête de recevoir les notifications de messages.';

  @override
  String get settingsNotificationPreviews => 'Aperçu des notifications';

  @override
  String get settingsNotificationPreviewsDescription =>
      'Afficher le contenu des messages dans les notifications et sur l’écran de verrouillage.';

  @override
  String get settingsChatReadReceipts =>
      'Envoyer les accusés de lecture des chats';

  @override
  String get settingsChatReadReceiptsDescription =>
      'Activé, l’ouverture d’un chat lorsque l’app est active envoie des accusés de lecture pour les messages visibles.';

  @override
  String get settingsChatSendOnEnter => 'Envoyer les chats avec Entrée';

  @override
  String get settingsChatSendOnEnterDescription =>
      'Activé, la touche Entrée envoie les messages de chat. Maj+Entrée insère une nouvelle ligne.';

  @override
  String get settingsEmailReadReceipts =>
      'Envoyer les accusés de lecture des e-mails';

  @override
  String get settingsEmailReadReceiptsDescription =>
      'Activé, l’ouverture d’un chat e-mail lorsque l’app est active envoie des accusés de lecture (MDN) pour les messages visibles.';

  @override
  String get settingsEmailSenderDisplayName => 'Nom de l’expéditeur';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      'Le nom que les destinataires peuvent voir dans le champ De. Cela ne modifie pas votre adresse e-mail.';

  @override
  String get externalEmailSenderNameDefaultHint =>
      'Laissez ce champ vide pour envoyer avec votre seule adresse e-mail.';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return 'Nom d’expéditeur enregistré : $displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => 'Adresse e-mail uniquement';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return 'Préféré : $displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => 'Modifier';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle => 'Nom de l’expéditeur';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      'Choisissez le nom d’expéditeur à utiliser pour les e-mails sortants.';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => 'Nom complet';

  @override
  String get settingsEmailSenderDisplayNameReset =>
      'Utiliser la valeur par défaut de l’adresse';

  @override
  String get settingsEmailSenderDisplayNameInvalid =>
      'Saisissez un nom d’expéditeur.';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return 'Le nom de l’expéditeur ne doit pas dépasser $max $unit.';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure =>
      'Impossible de mettre à jour le nom de l’expéditeur. Réessayez.';

  @override
  String get settingsEmailSenderDisplayNameReadFailure =>
      'Impossible de charger le nom d’expéditeur enregistré.';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      'Impossible de confirmer l’enregistrement. Actualisez pour vérifier le nom enregistré.';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => 'Non appliqué';

  @override
  String get settingsEmailSendOnEnter => 'Envoyer les e-mails avec Entrée';

  @override
  String get settingsEmailSendOnEnterDescription =>
      'Activé, la touche Entrée envoie les messages e-mail. Maj+Entrée insère une nouvelle ligne.';

  @override
  String get settingsEmailSendConfirmation =>
      'Confirmer avant l’envoi d’un e-mail';

  @override
  String get settingsEmailSendConfirmationDescription =>
      'Affiche une vérification des destinataires et du contenu avant chaque envoi d’e-mail.';

  @override
  String get settingsEmailComposerWatermark => 'Ajouter « Sent from Axichat »';

  @override
  String get settingsEmailComposerWatermarkDescription =>
      'Commencer les nouveaux e-mails par un texte que vous pouvez modifier ou supprimer.';

  @override
  String get settingsTypingIndicators => 'Envoyer les indicateurs de saisie';

  @override
  String get settingsTypingIndicatorsDescription =>
      'Permet aux autres dans le chat de voir quand vous tapez.';

  @override
  String get authCustomServerTitle => 'Serveur personnalisé';

  @override
  String get authCustomServerDescription =>
      'Choisissez le domaine du compte. Laissez-le vide pour utiliser axi.im. Pour un serveur personnalisé, saisissez son domaine ; les étapes de configuration sont sur https://github.com/axichat/selfhost.';

  @override
  String get authCustomServerSignupDescription =>
      'Saisissez le domaine du serveur personnalisé sur lequel vous voulez vous inscrire. Les serveurs personnalisés doivent être configurés avec https://github.com/axichat/selfhost avant que cette app puisse y créer des comptes.';

  @override
  String get authCustomServerLinkAccounts =>
      'Pour utiliser un compte de discussion ou e-mail existant, connectez-vous à Axichat. Ouvrez Paramètres → Compte et choisissez Connecter des comptes de discussion existants ou Connecter des comptes e-mail existants.';

  @override
  String get authCustomServerDomainOrIp => 'Domaine';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => 'Utiliser le DNS';

  @override
  String get authCustomServerUseSrv => 'Utiliser SRV';

  @override
  String get authCustomServerRequireDnssec => 'Exiger DNSSEC';

  @override
  String get authCustomServerXmppHostPlaceholder => 'Hôte XMPP (optionnel)';

  @override
  String get authCustomServerPortPlaceholder => 'Port';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'Hôte SMTP (optionnel)';

  @override
  String get authCustomServerImapHostPlaceholder => 'Hôte IMAP (optionnel)';

  @override
  String get authCustomServerApiPortPlaceholder => 'Port API';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      'URL de provisionnement e-mail (optionnel)';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder =>
      'Jeton public e-mail (optionnel)';

  @override
  String get authCustomServerReset => 'Réinitialiser vers axi.im';

  @override
  String get authCustomServerOpenSettings =>
      'Ouvrir les réglages du serveur personnalisé';

  @override
  String get authCustomServerAdvancedHint =>
      'Les options serveur avancées restent masquées jusqu’à ce que vous appuyiez sur le suffixe de nom d’utilisateur.';

  @override
  String get authUnregisterTitle => 'Désinscription';

  @override
  String get authUnregisterConfirmTitle => 'Supprimer le compte ?';

  @override
  String get authUnregisterConfirmMessage =>
      'Cela supprimera définitivement votre compte et les données locales. Cette action est irréversible.';

  @override
  String get authUnregisterConfirmAction => 'Supprimer le compte';

  @override
  String get authUnregisterProgressLabel =>
      'En attente de la suppression du compte';

  @override
  String get authPasswordPlaceholder => 'Mot de passe';

  @override
  String get authPasswordCurrentPlaceholder => 'Ancien mot de passe';

  @override
  String get authPasswordNewPlaceholder => 'Nouveau mot de passe';

  @override
  String get authPasswordConfirmNewPlaceholder =>
      'Confirmer le nouveau mot de passe';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      'Ce compte utilise un mot de passe géré par l’appareil. Le mot de passe actuel n’est pas requis sur cet appareil.';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      'Ce compte utilise un mot de passe géré par l’appareil. Axichat l’utilisera automatiquement pour confirmer la suppression.';

  @override
  String get authChangePasswordProgressLabel =>
      'En attente du changement de mot de passe';

  @override
  String get authLogoutTitle => 'Se déconnecter';

  @override
  String get authLogoutNormal => 'Se déconnecter';

  @override
  String get authLogoutNormalDescription => 'Se déconnecter de ce compte.';

  @override
  String get authLogoutInProgressDescription =>
      'Déconnexion en cours. Veuillez patienter.';

  @override
  String get authLogoutBurn => 'Supprimer le compte';

  @override
  String get authLogoutBurnDescription =>
      'Se déconnecter et effacer les données locales de ce compte.';

  @override
  String get chatAttachmentBlockedTitle => 'Pièce jointe bloquée';

  @override
  String get chatEmailImageBlockedLabel => 'Images bloquées';

  @override
  String get chatEmailImageFailedLabel => 'Image échouée';

  @override
  String get chatEmailLoadImagesButton => 'Charger les images';

  @override
  String get chatEmailInteractiveContentBlockedLabel =>
      'Contenu interactif bloqué pour votre sécurité';

  @override
  String get chatEmailUnblockInteractiveContentButton => 'Débloquer';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return 'Le $timestamp, $sender a écrit :';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender a écrit :';
  }

  @override
  String get chatEmailExpandQuoted => 'Développer le texte cité';

  @override
  String get chatEmailCollapseQuoted => 'Réduire le texte cité';

  @override
  String get chatEmailViewOriginalButton => 'Voir l’original';

  @override
  String get chatEmailViewingOriginalButton => 'Original affiché';

  @override
  String get chatEmailOriginalContentConfirmTitle => 'Voir l’e-mail original ?';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      'Voir l’e-mail original utilise le HTML brut de l’expéditeur. Axichat continue de bloquer les scripts et les images distantes respectent votre réglage d’images, mais les liens et le contenu distant peuvent exposer du suivi ou des destinations non sûres.';

  @override
  String get chatEmailInlineImagesUnsupportedLabel =>
      'Certaines images intégrées à l’e-mail ne peuvent pas être affichées.';

  @override
  String get chatAttachmentBlockedDescription =>
      'Chargez les pièces jointes d’inconnus uniquement si vous leur faites confiance. Nous les récupérerons une fois que vous aurez confirmé.';

  @override
  String get chatAttachmentLoad => 'Charger la pièce jointe';

  @override
  String get chatAttachmentUnavailable => 'Pièce jointe indisponible';

  @override
  String get chatAttachmentSendFailed =>
      'Impossible d’envoyer la pièce jointe.';

  @override
  String get chatAttachmentRetryUpload => 'Relancer l’envoi';

  @override
  String get chatAttachmentRemoveAttachment => 'Retirer la pièce jointe';

  @override
  String get chatAttachmentStatusUploading => 'Envoi de la pièce jointe…';

  @override
  String get chatAttachmentStatusQueued => 'En attente d’envoi';

  @override
  String get chatAttachmentStatusFailed => 'Échec de l’envoi';

  @override
  String get chatAttachmentLoading => 'Chargement de la pièce jointe';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return 'Chargement $percent';
  }

  @override
  String get chatAttachmentDownload => 'Télécharger la pièce jointe';

  @override
  String get commonDownload => 'Télécharger';

  @override
  String get chatAttachmentPreview => 'Aperçu';

  @override
  String get attachmentPreviewUnavailable =>
      'Aucun aperçu disponible pour ce fichier.';

  @override
  String get chatAttachmentDownloadAndPreview => 'Télécharger et prévisualiser';

  @override
  String get chatAttachmentDownloadAndOpen => 'Télécharger et ouvrir';

  @override
  String get chatAttachmentDownloadAndSave => 'Télécharger et enregistrer';

  @override
  String get chatAttachmentDownloadAndShare => 'Télécharger et partager';

  @override
  String get chatAttachmentExportTitle => 'Enregistrer la pièce jointe ?';

  @override
  String get chatAttachmentExportMessage =>
      'Cela copiera la pièce jointe vers le stockage partagé. Les exportations ne sont pas chiffrées et peuvent être lues par d\'autres apps. Continuer ?';

  @override
  String get chatAttachmentExportConfirm => 'Enregistrer';

  @override
  String get chatAttachmentExportCancel => 'Annuler';

  @override
  String get chatMediaMetadataWarningTitle =>
      'Les médias peuvent contenir des métadonnées';

  @override
  String get chatMediaMetadataWarningMessage =>
      'Les photos et vidéos peuvent contenir la localisation et des données de l\'appareil. Continuer ?';

  @override
  String get chatNotificationPreviewOptionInherit =>
      'Utiliser le réglage de l\'app';

  @override
  String get chatNotificationPreviewOptionShow =>
      'Toujours afficher les aperçus';

  @override
  String get chatNotificationPreviewOptionHide =>
      'Toujours masquer les aperçus';

  @override
  String get chatNotificationBehaviorOptionInherit => 'Hériter du global';

  @override
  String get chatNotificationBehaviorOptionMute => 'Couper ce chat';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify =>
      'Toujours notifier ce chat';

  @override
  String chatSettingInheritOption(Object value) {
    return 'Hériter ($value)';
  }

  @override
  String get chatSettingStateOn => 'Activé';

  @override
  String get chatSettingStateOff => 'Désactivé';

  @override
  String get chatAttachmentUnavailableDevice =>
      'La pièce jointe n\'est plus disponible sur cet appareil';

  @override
  String get chatAttachmentInvalidLink => 'Lien de pièce jointe invalide';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return 'Impossible d’ouvrir $target';
  }

  @override
  String get chatAttachmentTypeMismatchTitle =>
      'Type de pièce jointe incohérent';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return 'Cette pièce jointe indique $declared, mais le fichier semble être $detected. Son ouverture peut être risquée. Continuer ?';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => 'Ouvrir quand même';

  @override
  String get chatAttachmentHighRiskTitle => 'Fichier potentiellement dangereux';

  @override
  String get chatAttachmentHighRiskMessage =>
      'Ce type de fichier peut être dangereux à ouvrir. Nous recommandons de l’enregistrer et de le scanner avant de l’ouvrir. Continuer ?';

  @override
  String get chatAttachmentUnknownSize => 'Taille inconnue';

  @override
  String get chatAttachmentOnThisDevice => 'Sur cet appareil';

  @override
  String get chatAttachmentNotDownloadedYet => 'Pas encore téléchargé';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message (fichier : $fileName)';
  }

  @override
  String get chatAttachmentMenuHint => 'Ouvrir le menu pour les actions.';

  @override
  String get accessibilityActionsLabel => 'Actions d’accessibilité';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return 'Actions d’accessibilité ($shortcut)';
  }

  @override
  String get shorebirdUpdateAvailable =>
      'Mise à jour disponible : déconnectez-vous et redémarrez l’app';

  @override
  String get updatePromptTitle => 'Mise à jour disponible';

  @override
  String get updatePromptStoreMessage =>
      'Une version plus récente d’Axichat est disponible. Mettez à jour maintenant pour installer la dernière version.';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'La version $version d’Axichat est disponible. Mettez à jour maintenant pour installer la dernière version.';
  }

  @override
  String get updatePromptPatchReadyTitle => 'Correctif prêt';

  @override
  String get updatePromptPatchReadyMessage =>
      'Le dernier correctif Axichat est prêt. Redémarrez l’application pour l’appliquer.';

  @override
  String get updateStatusStoreAvailable => 'Mise à jour disponible';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return 'Mise à jour disponible : v$version';
  }

  @override
  String get updateStatusPatchReady =>
      'Correctif prêt : redémarrez l’application pour l’appliquer';

  @override
  String get updateStatusInProgress => 'Mise à jour en cours.';

  @override
  String get updateActionShowStatus => 'Afficher l’état de la mise à jour';

  @override
  String get updateActionUpdate => 'Mettre à jour';

  @override
  String get updateActionLater => 'Plus tard';

  @override
  String get updateActionOk => 'OK';

  @override
  String get updateActionFailed => 'Impossible de démarrer la mise à jour.';

  @override
  String get updateActionOpenFailed =>
      'Impossible d’ouvrir la page de mise à jour.';

  @override
  String get updateActionDeclined => 'La mise à jour a été refusée.';

  @override
  String get calendarEditTaskTitle => 'Modifier la tâche';

  @override
  String get calendarEditUnsavedChangesTitle =>
      'Modifications non enregistrées';

  @override
  String get calendarEditUnsavedChangesMessage =>
      'Enregistrer les modifications avant de fermer cette tâche ?';

  @override
  String get calendarEditDiscardChanges => 'Ignorer';

  @override
  String get calendarDateTimeLabel => 'Date et heure';

  @override
  String get calendarSelectDate => 'Sélectionner la date';

  @override
  String get calendarSelectTime => 'Sélectionner l’heure';

  @override
  String get calendarDurationLabel => 'Durée';

  @override
  String get calendarSelectDuration => 'Sélectionner la durée';

  @override
  String get calendarCriticalPathRepeatConflict =>
      'Une tâche sur un chemin critique ne peut pas se répéter. Désactivez la répétition ou retirez la tâche de tous les chemins actifs.';

  @override
  String get calendarAddToCriticalPath => 'Ajouter au chemin critique';

  @override
  String get calendarNoCriticalPathMembership => 'Aucun chemin critique';

  @override
  String get calendarGuestTitle => 'Calendrier invité';

  @override
  String get calendarGuestBanner => 'Mode invité - pas de synchronisation';

  @override
  String get calendarGuestModeLabel => 'Mode invité';

  @override
  String get calendarGuestModeDescription =>
      'Connectez-vous pour synchroniser les tâches et activer les rappels.';

  @override
  String get calendarNoTasksForDate => 'Aucune tâche pour cette date';

  @override
  String get calendarTapToCreateTask =>
      'Touchez + pour créer une nouvelle tâche';

  @override
  String get calendarQuickStats => 'Statistiques rapides';

  @override
  String get calendarDueReminders => 'Rappels dus';

  @override
  String get calendarNextTaskLabel => 'Prochaine tâche';

  @override
  String get calendarNone => 'Aucune';

  @override
  String get calendarViewLabel => 'Vue';

  @override
  String get calendarViewDay => 'Jour';

  @override
  String get calendarBackToDayView => 'Retour à la vue journalière';

  @override
  String get calendarViewWeek => 'Semaine';

  @override
  String get calendarViewMonth => 'Mois';

  @override
  String get calendarPreviousDate => 'Date précédente';

  @override
  String get calendarNextDate => 'Date suivante';

  @override
  String calendarPreviousUnit(Object unit) {
    return 'Précédent $unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return 'Suivant $unit';
  }

  @override
  String get calendarToday => 'Aujourd’hui';

  @override
  String get calendarUndo => 'Annuler';

  @override
  String get calendarRedo => 'Rétablir';

  @override
  String get calendarOpeningCreator => 'Ouverture du créateur de tâches...';

  @override
  String calendarWeekOf(Object date) {
    return 'Semaine du $date';
  }

  @override
  String get calendarStatusCompleted => 'Terminée';

  @override
  String get calendarStatusOverdue => 'En retard';

  @override
  String get calendarStatusDueSoon => 'Bientôt due';

  @override
  String get calendarStatusPending => 'En attente';

  @override
  String get calendarTaskCompletedMessage => 'Tâche terminée !';

  @override
  String get calendarTaskUpdatedMessage => 'Tâche mise à jour !';

  @override
  String get calendarErrorTitle => 'Erreur';

  @override
  String get calendarErrorTaskNotFound => 'Tâche introuvable';

  @override
  String get calendarErrorTitleEmpty => 'Le titre ne peut pas être vide';

  @override
  String get calendarErrorTitleTooLong => 'Titre trop long';

  @override
  String get calendarErrorDescriptionTooLong => 'Description trop longue';

  @override
  String get calendarErrorInputInvalid => 'Entrée non valide';

  @override
  String get calendarErrorAddFailed => 'Échec de l’ajout de la tâche';

  @override
  String get calendarErrorUpdateFailed => 'Échec de la mise à jour de la tâche';

  @override
  String get calendarErrorDeleteFailed => 'Échec de la suppression de la tâche';

  @override
  String get calendarErrorNetwork => 'Erreur réseau';

  @override
  String get calendarErrorStorage => 'Erreur de stockage';

  @override
  String get calendarErrorUnknown => 'Erreur inconnue';

  @override
  String get commonConfirm => 'Confirmer';

  @override
  String get commonOpen => 'Ouvrir';

  @override
  String get commonSelect => 'Sélectionner';

  @override
  String get commonExport => 'Exporter';

  @override
  String get commonFavorite => 'Favori';

  @override
  String get commonUnfavorite => 'Retirer des favoris';

  @override
  String get commonArchive => 'Archiver';

  @override
  String get commonUnarchive => 'Désarchiver';

  @override
  String get commonShow => 'Afficher';

  @override
  String get chatMessageViewHtmlAction => 'Afficher le HTML';

  @override
  String get chatMessageShowTextAction => 'Afficher le texte';

  @override
  String get commonHide => 'Masquer';

  @override
  String get blocklistBlockUser => 'Bloquer l’utilisateur';

  @override
  String get blocklistWaitingForUnblock => 'En attente de déblocage';

  @override
  String get blocklistUnblockAll => 'Débloquer tout';

  @override
  String get blocklistUnblock => 'Débloquer';

  @override
  String get blocklistBlock => 'Bloquer';

  @override
  String get blocklistAddTooltip => 'Ajouter à la liste bloquée';

  @override
  String get blocklistInvalidJid => 'Saisissez une adresse valide.';

  @override
  String get blocklistBlockedStatus => 'Bloqué';

  @override
  String blocklistBlockFailed(Object address) {
    return 'Échec du blocage de $address. Réessayez plus tard.';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return 'Échec du blocage de $count adresses. Réessayez plus tard.';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return 'Échec du déblocage de $address. Réessayez plus tard.';
  }

  @override
  String blocklistBlocked(Object address) {
    return '$address bloqué.';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return '$count adresses bloquées.';
  }

  @override
  String blocklistUnblocked(Object address) {
    return '$address débloqué.';
  }

  @override
  String get blocklistChangeUnconfirmed =>
      'La modification n’a pas pu être confirmée. Vérifiez la liste de blocage une fois ce compte reconnecté.';

  @override
  String get blocklistBlockingUnsupported =>
      'Le serveur ne prend pas en charge le blocage.';

  @override
  String get blocklistUnblockingUnsupported =>
      'Le serveur ne prend pas en charge le déblocage.';

  @override
  String get blocklistUnblockAllFailed =>
      'Impossible de débloquer les utilisateurs. Réessayez plus tard.';

  @override
  String get blocklistUnblockAllSuccess => 'Tout a été débloqué.';

  @override
  String get mucChangeNickname => 'Changer de pseudo';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return 'Changer de pseudo (actuel : $current)';
  }

  @override
  String get mucLeaveRoom => 'Quitter la salle';

  @override
  String get mucLeaveRoomConfirmTitle => 'Quitter le salon ?';

  @override
  String get mucLeaveRoomConfirmBody =>
      'Vous quitterez ce salon, et il sera fermé localement jusqu’à ce que vous le rejoigniez à nouveau.';

  @override
  String get mucDestroyRoom => 'Supprimer le salon';

  @override
  String get mucDestroyRoomConfirmTitle => 'Supprimer le salon ?';

  @override
  String get mucDestroyRoomConfirmBody =>
      'Cette action supprime le salon pour tous les membres, y compris ceux qui sont hors ligne.';

  @override
  String get mucNoMembers => 'Aucun membre pour l’instant';

  @override
  String get mucInviteUsers => 'Inviter des utilisateurs';

  @override
  String get mucSendInvites => 'Envoyer les invitations';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      'Seuls les contacts XMPP 1:1 du domaine de votre compte peuvent être invités dans des salons.';

  @override
  String get mucChangeNicknameTitle => 'Changer de pseudo';

  @override
  String get mucEnterNicknamePlaceholder => 'Saisir un pseudo';

  @override
  String get mucUpdateNickname => 'Mettre à jour';

  @override
  String get mucMembersTitle => 'Membres';

  @override
  String get mucMemberListMayBeIncomplete =>
      'Cette liste peut être incomplète. Certains membres de la salle peuvent être masqués par le serveur ou par votre rôle dans la salle.';

  @override
  String get mucEditAvatar => 'Modifier l’avatar de la salle';

  @override
  String get mucAvatarMenuDescription =>
      'Les membres de la salle verront cet avatar.';

  @override
  String get mucInviteUser => 'Inviter un utilisateur';

  @override
  String get mucSectionOwners => 'Propriétaires';

  @override
  String get mucSectionAdmins => 'Administrateurs';

  @override
  String get mucSectionModerators => 'Modérateurs';

  @override
  String get mucSectionMembers => 'Membres';

  @override
  String get mucSectionParticipants => 'Participants';

  @override
  String get mucSectionVisitors => 'Visiteurs';

  @override
  String get mucRoleOwner => 'Propriétaire';

  @override
  String get mucRoleAdmin => 'Administrateur';

  @override
  String get mucRoleMember => 'Membre';

  @override
  String get mucRoleParticipant => 'Participant';

  @override
  String get mucRoleVisitor => 'Visiteur';

  @override
  String get mucRoleModerator => 'Modérateur';

  @override
  String get mucActionOpenChat => 'Ouvrir le chat';

  @override
  String get mucActionKick => 'Exclure';

  @override
  String get mucActionBan => 'Bannir';

  @override
  String get mucActionMakeMember => 'Nommer membre';

  @override
  String get mucActionMakeAdmin => 'Nommer admin';

  @override
  String get mucActionMakeOwner => 'Nommer propriétaire';

  @override
  String get mucActionGrantModerator => 'Donner le statut modérateur';

  @override
  String get mucActionRevokeModerator => 'Retirer le statut modérateur';

  @override
  String get chatsEmptyList => 'Pas encore de chats';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return 'Supprimer $chatTitle et ses messages de cet appareil ? Les e-mails seront aussi supprimés de votre boîte mail. Les copies sur d’autres appareils peuvent rester.';
  }

  @override
  String get chatsDeleteMessagesOption => 'Supprimer aussi les messages';

  @override
  String get chatsDeleteSuccess => 'Discussion supprimée.';

  @override
  String get chatsExportNoContent => 'Aucun texte à exporter';

  @override
  String get chatsExportShareText => 'Export de chat depuis Axichat';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return 'Chat avec $chatTitle';
  }

  @override
  String get chatsExportSuccess => 'Chat exporté';

  @override
  String get chatsExportIncomplete =>
      'Export enregistré avec des avertissements';

  @override
  String get chatsExportIncompleteMessage =>
      'Certains contenus e-mail ou pièces jointes n\'ont pas été inclus; consultez warnings.txt dans le ZIP.';

  @override
  String get chatsExportFailure => 'Impossible d’exporter le chat';

  @override
  String get chatExportWarningTitle => 'Exporter l’historique du chat';

  @override
  String get chatExportWarningMessage =>
      'Les exports de chat ne sont pas chiffrés et peuvent être lus par d\'autres apps ou services cloud.';

  @override
  String get chatsArchivedRestored => 'Chat restauré';

  @override
  String get chatsArchivedHint => 'Chat archivé (Paramètres → Chats archivés)';

  @override
  String get chatsVisibleNotice => 'Le chat est à nouveau visible';

  @override
  String get chatsHiddenNotice =>
      'Chat masqué (utilisez le filtre pour l’afficher)';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# messages non lus',
      one: '# message non lu',
      zero: 'Aucun message non lu',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint =>
      'Appuyez pour désélectionner le chat';

  @override
  String get chatsSemanticsSelectHint => 'Appuyez pour sélectionner le chat';

  @override
  String get chatsSemanticsOpenHint => 'Appuyez pour ouvrir le chat';

  @override
  String get chatsHideActions => 'Masquer les actions du chat';

  @override
  String get chatsShowActions => 'Afficher les actions du chat';

  @override
  String get chatsSelectedLabel => 'Chat sélectionné';

  @override
  String get chatsSelectLabel => 'Sélectionner le chat';

  @override
  String get chatsExportFileLabel => 'discussions';

  @override
  String get chatSelectionExportEmptyTitle => 'Aucun message à exporter';

  @override
  String get chatSelectionExportEmptyMessage =>
      'Sélectionnez des chats avec du contenu texte';

  @override
  String get chatSelectionExportShareText => 'Exports de chat depuis Axichat';

  @override
  String get chatSelectionExportShareSubject => 'Export de chats Axichat';

  @override
  String get chatSelectionExportReadyTitle => 'Export enregistré';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# chats enregistrés',
      one: '# chat enregistré',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => 'Échec de l’export';

  @override
  String get chatSelectionExportFailedMessage =>
      'Impossible d’exporter les chats sélectionnés';

  @override
  String get chatSelectionDeleteConfirmTitle => 'Supprimer les chats ?';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Supprimer # discussions et leurs messages de cet appareil ? Cela supprime aussi des e-mails de votre boîte mail. Les copies sur d’autres appareils peuvent rester.',
      one:
          'Supprimer 1 discussion et ses messages de cet appareil ? Cela supprime aussi des e-mails de votre boîte mail. Les copies sur d’autres appareils peuvent rester.',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => 'Créer un chat de groupe';

  @override
  String get chatsCreateGroupSuccess => 'Discussion de groupe créée.';

  @override
  String get chatsCreateGroupFailure =>
      'Impossible de créer la discussion de groupe.';

  @override
  String get chatsCreateGroupAlreadyExists =>
      'Une discussion de groupe avec ce nom existe déjà.';

  @override
  String get chatsRefreshFailed => 'Synchronisation échouée.';

  @override
  String get chatsRoomLabel => 'Salle';

  @override
  String get chatsCreateChatRoomTitle => 'Créer une salle de chat';

  @override
  String get chatsCreateChatRoomAction => 'Créer la salle';

  @override
  String get chatsRoomNamePlaceholder => 'Nom';

  @override
  String chatsRoomAccountHint(String account) {
    return 'Ce groupe utilisera $account. Les comptes associés ne peuvent pas créer de groupes.';
  }

  @override
  String get chatsRoomNameRequiredError =>
      'Le nom de la salle ne peut pas être vide.';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return 'Les noms de salle ne peuvent pas contenir $character.';
  }

  @override
  String get chatUnavailable => 'Cette discussion n’est plus disponible.';

  @override
  String get chatsArchiveTitle => 'Archives';

  @override
  String get chatsArchiveEmpty => 'Aucun chat archivé pour l’instant';

  @override
  String calendarTileNow(Object title) {
    return 'Maintenant : $title';
  }

  @override
  String calendarTileNext(Object title) {
    return 'Suivant : $title';
  }

  @override
  String get calendarTileNone => 'Aucune tâche à venir';

  @override
  String get calendarViewDayShort => 'J';

  @override
  String get calendarViewWeekShort => 'S';

  @override
  String get calendarViewMonthShort => 'M';

  @override
  String get calendarShowCompleted => 'Afficher terminées';

  @override
  String get calendarHideCompleted => 'Masquer terminées';

  @override
  String get rosterAddTooltip => 'Ajouter au carnet d’adresses';

  @override
  String get rosterAddLabel => 'Ajouter un contact';

  @override
  String get rosterAddTitle => 'Ajouter un contact';

  @override
  String rosterAddedToContacts(Object user) {
    return '$user ajouté aux contacts.';
  }

  @override
  String get rosterEmpty => 'Aucun contact pour l’instant';

  @override
  String get rosterCompose => 'Composer';

  @override
  String rosterRemoveConfirm(Object jid) {
    return 'Retirer $jid des contacts ?';
  }

  @override
  String get rosterInvitesEmpty => 'Aucune invitation pour l’instant';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return 'Refuser l’invitation de $jid ?';
  }

  @override
  String get rosterAddContactTooltip => 'Ajouter un contact';

  @override
  String get contactsDisplayNameLabel => 'Nom affiché';

  @override
  String get contactsNewLabel => 'Nouveau';

  @override
  String get contactsLocalOnlyLabel => 'Sur cet appareil';

  @override
  String get contactsNoLongerAvailable => 'Ce contact n’est plus disponible.';

  @override
  String get contactsLoadFailed => 'Impossible de charger les contacts.';

  @override
  String get contactsDetailsLoadFailed =>
      'Impossible de charger les coordonnées du contact.';

  @override
  String get contactsDetailsSectionTitle => 'Détails';

  @override
  String get contactsFolderRoutingDetailLabel => 'Appartient à';

  @override
  String get contactsAddressLabel => 'Adresse';

  @override
  String get contactsShowAll => 'Afficher tous les contacts';

  @override
  String get contactsStoredLabel => 'Enregistré';

  @override
  String get contactsChatContactLabel => 'Contact de chat';

  @override
  String get contactsEmailContactLabel => 'Contact e-mail';

  @override
  String get contactsMessagesLabel => 'Messages';

  @override
  String get contactsEmailLabel => 'E-mail';

  @override
  String get contactsMessagesNameLabel => 'Nom dans les messages';

  @override
  String get contactsEmailNameLabel => 'Nom e-mail';

  @override
  String get contactsGivenNameLabel => 'Prénom';

  @override
  String get contactsAdditionalNameLabel => 'Deuxième prénom';

  @override
  String get contactsFamilyNameLabel => 'Nom';

  @override
  String get contactsPrefixLabel => 'Préfixe';

  @override
  String get contactsSuffixLabel => 'Suffixe';

  @override
  String get contactsNicknameLabel => 'Surnom';

  @override
  String get contactsOrganizationLabel => 'Organisation';

  @override
  String get contactsBirthdayLabel => 'Anniversaire';

  @override
  String get contactsAnniversaryLabel => 'Date anniversaire';

  @override
  String get contactsEmailsLabel => 'Adresses e-mail';

  @override
  String get contactsXmppAddressesLabel => 'Adresses de chat';

  @override
  String get contactsPhonesLabel => 'Numéros de téléphone';

  @override
  String get contactsUrlsLabel => 'Sites web';

  @override
  String get contactsPostalAddressesLabel => 'Adresses';

  @override
  String get contactsNoteLabel => 'Notes';

  @override
  String get contactsOnePerLineHint => 'Une par ligne';

  @override
  String get contactsDateValueHint => 'AAAA-MM-JJ';

  @override
  String get contactsOpenChat => 'Ouvrir le chat';

  @override
  String get contactsComposeEmail => 'Rédiger un e-mail';

  @override
  String get contactsEmailUnavailableLabel =>
      'L’e-mail n’est pas disponible pour le moment.';

  @override
  String get contactsRemoveContactLabel => 'Supprimer le contact';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return 'Supprimer $jid des contacts ?';
  }

  @override
  String get contactsRemoveXmppLabel => 'Retirer le contact de chat';

  @override
  String get contactsRemoveEmailLabel => 'Retirer le contact e-mail';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return 'Retirer $jid des contacts e-mail ?';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => 'Saisissez une adresse valide.';

  @override
  String get sessionCapabilityChat => 'Chat';

  @override
  String get sessionCapabilityEmail => 'E-mail';

  @override
  String get sessionCapabilityStatusConnected => 'Connecté';

  @override
  String get sessionCapabilityStatusConnecting => 'Connexion';

  @override
  String get sessionCapabilityStatusError => 'Erreur';

  @override
  String get sessionCapabilityStatusOffline => 'Hors ligne';

  @override
  String get sessionCapabilityStatusOff => 'Désactivé';

  @override
  String get sessionCapabilityStatusSyncing => 'Synchronisation';

  @override
  String get emailSyncMessageSyncing => 'Synchronisation des e-mails...';

  @override
  String get emailSyncMessageConnecting =>
      'Connexion aux serveurs de messagerie...';

  @override
  String get emailSyncMessageDisconnected =>
      'Déconnecté des serveurs de messagerie.';

  @override
  String get emailSyncMessageGroupMembershipChanged =>
      'L\'adhésion au groupe e-mail a changé. Rouvrez la discussion.';

  @override
  String get emailSyncMessageHistorySyncing =>
      'Synchronisation de l\'historique des e-mails...';

  @override
  String get emailSyncMessageRetrying =>
      'La synchronisation des e-mails réessaiera bientôt...';

  @override
  String get emailSyncMessageRefreshing =>
      'Actualisation de la synchro e-mail après une interruption…';

  @override
  String get emailSyncMessageRefreshFailed =>
      'Impossible d’actualiser la synchro e-mail. Essayez de rouvrir l’app.';

  @override
  String get authChangePasswordPending => 'Mise à jour du mot de passe...';

  @override
  String get authEndpointAdvancedHint => 'Options avancées';

  @override
  String get authEndpointApiPortPlaceholder => 'Port API';

  @override
  String get authEndpointDescription =>
      'Configurer les points de terminaison XMPP/SMTP pour ce compte.';

  @override
  String get authEndpointDomainPlaceholder => 'Domaine';

  @override
  String get authEndpointPortPlaceholder => 'Port';

  @override
  String get authEndpointRequireDnssecLabel => 'Exiger DNSSEC';

  @override
  String get authEndpointReset => 'Réinitialiser';

  @override
  String get authEndpointSmtpHostPlaceholder => 'Hôte SMTP';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => 'Configuration des points de terminaison';

  @override
  String get authEndpointUseDnsLabel => 'Utiliser DNS';

  @override
  String get authEndpointUseSrvLabel => 'Utiliser SRV';

  @override
  String get authEndpointXmppHostPlaceholder => 'Hôte XMPP';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => 'Désinscription...';

  @override
  String calendarAddTaskError(Object details) {
    return 'Impossible d\'ajouter la tâche : $details';
  }

  @override
  String get calendarBackToCalendar => 'Retour au calendrier';

  @override
  String get calendarLoadingMessage => 'Chargement du calendrier...';

  @override
  String get calendarCriticalPathAddTask => 'Ajouter une tâche';

  @override
  String get calendarCriticalPathAddToTitle => 'Ajouter au chemin critique';

  @override
  String get calendarCriticalPathCreatePrompt =>
      'Créez un chemin critique pour commencer';

  @override
  String get calendarCriticalPathDragHint =>
      'Faites glisser les tâches pour réorganiser';

  @override
  String get calendarTaskDragShowcaseTitle => 'Faites glisser les tâches';

  @override
  String get calendarTaskDragShowcaseDescription =>
      'Faites glisser les tâches vers la grille pour les planifier, vers les listes pour les déplacer ou les réorganiser, vers les bords de l\'écran pour changer de page, ou vers la barre inférieure pour changer de vue.';

  @override
  String get calendarTaskDragHoldShowcaseTitle => 'Maintenez pour déplacer';

  @override
  String get calendarTaskDragHoldShowcaseDescription =>
      'Maintenez une tâche pour commencer à la déplacer.';

  @override
  String get calendarTaskDragGridDropTipTitle => 'Planifier la tâche';

  @override
  String get calendarTaskDragGridDropTipDescription =>
      'Déposez-la sur la grille pour planifier la tâche.';

  @override
  String get calendarTaskDragListDropTipTitle => 'Déplacer la tâche';

  @override
  String get calendarTaskDragListDropTipDescription =>
      'Déposez-la sur une liste pour déplacer ou réorganiser la tâche.';

  @override
  String get calendarTaskDragPageEdgeTipTitle => 'Changer de page';

  @override
  String get calendarTaskDragPageEdgeTipDescription =>
      'Faites glisser vers le bord de la grille pour changer de page.';

  @override
  String get calendarTaskDragBottomBarTipTitle => 'Changer de vue';

  @override
  String get calendarTaskDragBottomBarTipDescription =>
      'Faites glisser vers la barre inférieure pour passer du planning aux listes de tâches.';

  @override
  String get calendarCriticalPathEmptyTasks =>
      'Aucune tâche dans ce chemin pour le moment';

  @override
  String get calendarCriticalPathNameEmptyError => 'Saisissez un nom';

  @override
  String get calendarCriticalPathNamePlaceholder => 'Nom du chemin critique';

  @override
  String get calendarCriticalPathNamePrompt => 'Nom';

  @override
  String get calendarCriticalPathTaskOrderTitle => 'Ordonner les tâches';

  @override
  String get calendarCriticalPathsAll => 'Tous les chemins';

  @override
  String get calendarCriticalPathsEmpty =>
      'Aucun chemin critique pour l\'instant';

  @override
  String get calendarCriticalPathsNew => 'Nouveau chemin critique';

  @override
  String get calendarCriticalPathRenameTitle => 'Renommer le chemin critique';

  @override
  String get calendarCriticalPathDeleteTitle => 'Supprimer le chemin critique';

  @override
  String get calendarCriticalPathsTitle => 'Chemins critiques';

  @override
  String get calendarCriticalPathShareAction => 'Partager dans le chat';

  @override
  String get calendarCriticalPathShareTitle => 'Partager le chemin critique';

  @override
  String get calendarCriticalPathShareSubtitle =>
      'Envoyez un chemin critique dans un chat.';

  @override
  String get calendarCriticalPathShareTargetLabel => 'Partager avec';

  @override
  String get calendarCriticalPathShareButtonLabel => 'Partager';

  @override
  String get calendarCriticalPathShareMissingChats => 'Aucun chat disponible.';

  @override
  String get calendarCriticalPathShareMissingRecipient =>
      'Sélectionnez un chat pour partager.';

  @override
  String get calendarCriticalPathShareMissingService =>
      'Le partage du calendrier n\'est pas disponible.';

  @override
  String get calendarCriticalPathShareFailed =>
      'Échec du partage du chemin critique.';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks =>
      'Un chemin critique doit contenir au moins deux tâches disponibles pour être partagé.';

  @override
  String get calendarCriticalPathShareSuccess => 'Chemin critique partagé.';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$completed sur $total tâches terminées dans l\'ordre',
      one: '$completed sur $total tâche terminée dans l\'ordre',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint =>
      'Terminez les tâches dans l\'ordre indiqué pour avancer.';

  @override
  String get calendarCriticalPathProgressLabel => 'Progression';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => 'Cibler';

  @override
  String get calendarCriticalPathUnfocus => 'Retirer le focus';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '\"$name\" est ciblé.';
  }

  @override
  String get calendarCriticalPathCompletedLabel => 'Terminées';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return 'Sera ajouté à \"$name\" lors de l\'enregistrement';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return '\"$name\" créé et mis en file d\'attente';
  }

  @override
  String get calendarCriticalPathUnavailable =>
      'Les chemins critiques ne sont pas disponibles dans cette vue.';

  @override
  String get calendarCriticalPathAddAfterSaveFailed =>
      'La tâche a été enregistrée, mais n\'a pas pu être ajoutée à un chemin critique.';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ajouté $count tâches à \"$name\".',
      one: 'Ajouté à \"$name\".',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '\"$name\" créé et tâches ajoutées.',
      one: '\"$name\" créé et tâche ajoutée.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossible d\'ajouter les tâches à un chemin critique.',
      one: 'Impossible d\'ajouter la tâche à un chemin critique.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Les tâches sont déjà dans ce chemin critique.',
      one: 'La tâche est déjà dans ce chemin critique.',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed =>
      'Impossible de créer un chemin critique.';

  @override
  String get calendarTaskSearchTitle => 'Rechercher des tâches';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return 'Ajouter à $name';
  }

  @override
  String get calendarTaskSearchSubtitle =>
      'Recherchez des titres, descriptions, lieux, catégories, priorités et échéances.';

  @override
  String get calendarTaskSearchAddToSubtitle =>
      'Touchez une tâche pour l\'ajouter à l\'ordre du chemin critique.';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt =>
      'Commencez à taper pour rechercher des tâches';

  @override
  String get calendarTaskSearchEmptyNoResults => 'Aucune tâche correspondante';

  @override
  String get calendarTaskSearchEmptyHint =>
      'Utilisez des filtres comme title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => 'Planifiées';

  @override
  String get calendarTaskSearchFilterUnscheduled => 'Non planifiées';

  @override
  String get calendarTaskSearchFilterReminders => 'Rappels';

  @override
  String get calendarTaskSearchFilterOpen => 'Ouvertes';

  @override
  String get calendarTaskSearchFilterCompleted => 'Terminées';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return 'Échéance $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return 'En retard · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return 'Supprimer \"$title\" ?';
  }

  @override
  String get calendarErrorTitleEmptyFriendly =>
      'Le titre ne peut pas être vide';

  @override
  String get calendarExportFormatIcsSubtitle =>
      'À utiliser avec les clients calendrier';

  @override
  String get calendarExportFormatIcsTitle => 'Exporter .ics';

  @override
  String calendarRemovePathConfirm(Object name) {
    return 'Retirer cette tâche de \"$name\" ?';
  }

  @override
  String get calendarSandboxHint =>
      'Planifiez les tâches ici avant de les affecter à un chemin.';

  @override
  String get chatAlertHide => 'Masquer';

  @override
  String get chatAlertIgnore => 'Ignorer';

  @override
  String get chatAttachmentTapToLoad => 'Touchez pour charger';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return '$recipient ajouté';
  }

  @override
  String get chatMessageAddRecipients => 'Ajouter des destinataires';

  @override
  String get chatMessageCreateChat => 'Créer un chat';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return 'Impossible de créer le chat : $reason';
  }

  @override
  String get chatMessageInfoDevice => 'Appareil';

  @override
  String get chatMessageInfoError => 'Erreur';

  @override
  String get chatMessageInfoProtocol => 'Protocole';

  @override
  String get chatMessageInfoTimestamp => 'Horodatage';

  @override
  String get chatMessageOpenChat => 'Ouvrir le chat';

  @override
  String get chatMessageStatusDisplayed => 'Lu';

  @override
  String get chatMessageStatusReceived => 'Reçu';

  @override
  String get chatMessageStatusSent => 'Envoyé';

  @override
  String get commonActions => 'Opérations';

  @override
  String get commonNext => 'Suivant';

  @override
  String get commonPrevious => 'Précédent';

  @override
  String emailDemoAccountLabel(Object account) {
    return 'Compte : $account';
  }

  @override
  String get emailDemoDefaultMessage => 'Bonjour de la part d’Axichat';

  @override
  String get emailDemoDisplayNameSelf => 'Moi';

  @override
  String get emailDemoErrorMissingPassphrase =>
      'Phrase secrète de base de données manquante.';

  @override
  String get emailDemoErrorMissingPrefix =>
      'Préfixe de base de données manquant.';

  @override
  String get emailDemoErrorMissingProfile =>
      'Aucun profil principal trouvé. Connectez-vous d’abord.';

  @override
  String get emailDemoMessageLabel => 'Message de démo';

  @override
  String get emailDemoProvisionButton => 'Provisionner l’e-mail';

  @override
  String get emailDemoSendButton => 'Envoyer le message de démo';

  @override
  String get emailDemoStatusIdle => 'Inactif';

  @override
  String emailDemoStatusLabel(Object status) {
    return 'Statut : $status';
  }

  @override
  String get emailDemoStatusLoginToProvision =>
      'Connectez-vous pour provisionner l’e-mail.';

  @override
  String get emailDemoStatusNotProvisioned => 'Non provisionné';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return 'Échec du provisionnement : $error';
  }

  @override
  String get emailDemoStatusProvisionFirst => 'Provisionnez d’abord un compte.';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return 'Provisionné $address';
  }

  @override
  String get emailDemoStatusProvisioning => 'Provisionnement du compte e-mail…';

  @override
  String get emailDemoStatusReady => 'Prêt';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return 'Échec de l’envoi : $error';
  }

  @override
  String get emailDemoStatusSending => 'Envoi du message de démo…';

  @override
  String emailDemoStatusSent(Object id) {
    return 'Message de démo envoyé (id=$id)';
  }

  @override
  String get emailDemoTitle => 'Démo du transport e-mail';

  @override
  String get verificationAddLabelPlaceholder => 'Ajouter un libellé';

  @override
  String get verificationFingerprintChanged =>
      'La clé de cet appareil a changé. Contrôlez la nouvelle empreinte avant de vérifier la clé.';

  @override
  String get verificationFailed =>
      'Impossible de mettre à jour le chiffrement. Réessayez.';

  @override
  String get verificationCurrentDevice => 'Appareil actuel';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'ID : $id';
  }

  @override
  String get verificationNotTrusted => 'Non fiable';

  @override
  String get verificationRegenerateDevice => 'Régénérer l’appareil';

  @override
  String get verificationRegenerateWarning =>
      'Faites ceci uniquement si vous êtes expert.';

  @override
  String get verificationTrustBlind => 'Confiance aveugle';

  @override
  String get verificationTrustNone => 'Aucune confiance';

  @override
  String get verificationTrustVerified => 'Vérifié';

  @override
  String get verificationTrusted => 'Fiable';

  @override
  String get avatarSavedMessage => 'Avatar enregistré.';

  @override
  String get avatarOpenError => 'Impossible d\'ouvrir ce fichier.';

  @override
  String get avatarReadError => 'Impossible de lire ce fichier.';

  @override
  String get avatarInvalidImageError =>
      'Ce fichier n\'est pas une image valide.';

  @override
  String get avatarProcessError => 'Impossible de traiter cette image.';

  @override
  String get avatarTemplateLoadError =>
      'Échec du chargement de cette option d\'avatar.';

  @override
  String get avatarMissingDraftError => 'Choisis ou crée un avatar d\'abord.';

  @override
  String get avatarXmppDisconnectedError =>
      'Connecte-toi à XMPP avant d\'enregistrer ton avatar.';

  @override
  String get avatarPublishRejectedError =>
      'Ton serveur a rejeté la publication de l\'avatar.';

  @override
  String get avatarPublishTimeoutError =>
      'Le téléversement de l\'avatar a expiré. Réessaie.';

  @override
  String get avatarPublishGenericError =>
      'Impossible de publier l\'avatar. Vérifie ta connexion et réessaie.';

  @override
  String get avatarPublishUnexpectedError =>
      'Erreur inattendue lors du téléversement de l\'avatar.';

  @override
  String get avatarCropTitle => 'Rogner et cadrer';

  @override
  String get avatarCropDescription =>
      'Faites glisser ou redimensionnez le carré pour définir le recadrage. Recentrez-le et suivez le cercle pour correspondre à l’avatar enregistré.';

  @override
  String get avatarCropPlaceholder =>
      'Ajoutez une photo ou choisissez un avatar par défaut pour ajuster le cadrage.';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return 'Recadrage de $pixels px';
  }

  @override
  String get avatarCropSavedSize => 'Enregistré en 256×256 • < 64 Ko';

  @override
  String get avatarBackgroundTitle => 'Couleur d’arrière-plan';

  @override
  String get avatarBackgroundDescription =>
      'Utilisez la roue ou les préréglages pour teinter les avatars transparents avant l’enregistrement.';

  @override
  String get avatarBackgroundWheelTitle => 'Roue et hex';

  @override
  String get avatarBackgroundWheelDescription =>
      'Faites glisser la roue ou saisissez une valeur hexadécimale.';

  @override
  String get avatarBackgroundTransparent => 'Transparence';

  @override
  String get avatarBackgroundPreview =>
      'Aperçu de la teinte circulaire enregistrée.';

  @override
  String get avatarDefaultsTitle => 'Avatars par défaut';

  @override
  String get avatarCategoryAbstract => 'Abstrait';

  @override
  String get avatarCategoryStem => 'STEM';

  @override
  String get avatarCategorySports => 'Sport';

  @override
  String get avatarCategoryMusic => 'Musique';

  @override
  String get avatarCategoryMisc => 'Loisirs et jeux';

  @override
  String avatarTemplateAbstract(Object index) {
    return 'Abstrait $index';
  }

  @override
  String get avatarTemplateAtom => 'Atome';

  @override
  String get avatarTemplateBeaker => 'Bécher';

  @override
  String get avatarTemplateCompass => 'Boussole';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => 'Engrenage';

  @override
  String get avatarTemplateGlobe => 'Globe';

  @override
  String get avatarTemplateLaptop => 'Ordinateur portable';

  @override
  String get avatarTemplateMicroscope => 'Microscope';

  @override
  String get avatarTemplateRobot => 'Robot';

  @override
  String get avatarTemplateStethoscope => 'Stéthoscope';

  @override
  String get avatarTemplateTelescope => 'Télescope';

  @override
  String get avatarTemplateArchery => 'Tir à l’arc';

  @override
  String get avatarTemplateBaseball => 'Baseball';

  @override
  String get avatarTemplateBasketball => 'Basket-ball';

  @override
  String get avatarTemplateBoxing => 'Boxe';

  @override
  String get avatarTemplateCycling => 'Cyclisme';

  @override
  String get avatarTemplateDarts => 'Fléchettes';

  @override
  String get avatarTemplateFootball => 'Football américain';

  @override
  String get avatarTemplateGolf => 'Golf';

  @override
  String get avatarTemplatePingPong => 'Ping-pong';

  @override
  String get avatarTemplateSkiing => 'Ski';

  @override
  String get avatarTemplateSoccer => 'Football';

  @override
  String get avatarTemplateTennis => 'Tennis';

  @override
  String get avatarTemplateVolleyball => 'Volley-ball';

  @override
  String get avatarTemplateDrums => 'Batterie';

  @override
  String get avatarTemplateElectricGuitar => 'Guitare électrique';

  @override
  String get avatarTemplateGuitar => 'Guitare';

  @override
  String get avatarTemplateMicrophone => 'Micro';

  @override
  String get avatarTemplatePiano => 'Piano';

  @override
  String get avatarTemplateSaxophone => 'Saxophone';

  @override
  String get avatarTemplateViolin => 'Violon';

  @override
  String get avatarTemplateCards => 'Cartes';

  @override
  String get avatarTemplateChess => 'Échecs';

  @override
  String get avatarTemplateChessAlt => 'Échecs alt';

  @override
  String get avatarTemplateDice => 'Dés';

  @override
  String get avatarTemplateDiceAlt => 'Dés alt';

  @override
  String get avatarTemplateEsports => 'Esport';

  @override
  String get avatarTemplateSword => 'Épée';

  @override
  String get avatarTemplateVideoGames => 'Jeux vidéo';

  @override
  String get avatarTemplateVideoGamesAlt => 'Jeux vidéo alt';

  @override
  String get commonDone => 'Terminé';

  @override
  String get commonRename => 'Renommer';

  @override
  String get calendarHour => 'Heure';

  @override
  String get calendarMinute => 'Minute';

  @override
  String get calendarPasteTaskHere => 'Coller la tâche ici';

  @override
  String get calendarQuickAddTask => 'Ajouter une tâche rapide';

  @override
  String get calendarSplitTaskAt => 'Diviser la tâche à';

  @override
  String get calendarAddDayEvent => 'Ajouter un événement du jour';

  @override
  String get calendarZoomOut => 'Dézoomer (Ctrl/Cmd + -)';

  @override
  String get calendarZoomIn => 'Zoomer (Ctrl/Cmd + +)';

  @override
  String get calendarChecklistItem => 'Élément de liste';

  @override
  String get calendarRemoveItem => 'Supprimer l\'élément';

  @override
  String get calendarChecklistAddHint => 'Ajouter un élément';

  @override
  String get calendarAddChecklistItem => 'Ajouter un élément à la liste';

  @override
  String get calendarRepeatTimes => 'Répétitions';

  @override
  String get calendarDayEventHint => 'Anniversaire, jour férié ou note';

  @override
  String get calendarOptionalDetails => 'Détails facultatifs';

  @override
  String get calendarDates => 'Plage de dates';

  @override
  String get calendarTaskEntryHint => 'Que faut-il faire ?';

  @override
  String get calendarDescriptionLabel => 'Détails';

  @override
  String get calendarLocationLabel => 'Lieu';

  @override
  String get calendarSetDeadline => 'Définir une échéance';

  @override
  String get calendarTaskTitleHint => 'Titre de la tâche';

  @override
  String get calendarDescriptionOptionalHint => 'Description (facultatif)';

  @override
  String get calendarLocationOptionalHint => 'Lieu (facultatif)';

  @override
  String get calendarCloseTooltip => 'Fermer';

  @override
  String get calendarBranch => 'Branche';

  @override
  String get calendarPickDifferentTask =>
      'Choisir une autre tâche pour ce créneau';

  @override
  String get calendarSyncRequest => 'Demander';

  @override
  String get calendarSyncPush => 'Envoyer';

  @override
  String get calendarImportant => 'Essentiel';

  @override
  String get calendarUrgent => 'Prioritaire';

  @override
  String get calendarClearSchedule => 'Effacer le planning';

  @override
  String get calendarEditTaskTooltip => 'Modifier la tâche';

  @override
  String get calendarDeleteTaskTooltip => 'Supprimer la tâche';

  @override
  String get calendarBackToChats => 'Retour aux discussions';

  @override
  String get calendarBackToLogin => 'Retour à la connexion';

  @override
  String get calendarRemindersSection => 'Rappels';

  @override
  String get settingsAutoLoadEmailImages =>
      'Charger automatiquement les images des e-mails';

  @override
  String get settingsAutoLoadEmailImagesDescription =>
      'Peut révéler votre adresse IP aux expéditeurs';

  @override
  String get settingsAutoDownloadImages =>
      'Télécharger automatiquement les images';

  @override
  String get settingsAutoDownloadImagesDescription =>
      'S’applique lorsque ce chat autorise les téléchargements automatiques.';

  @override
  String get settingsAutoDownloadVideos =>
      'Télécharger automatiquement les vidéos';

  @override
  String get settingsAutoDownloadVideosDescription =>
      'S’applique lorsque ce chat autorise les téléchargements automatiques.';

  @override
  String get settingsAutoDownloadDocuments =>
      'Télécharger automatiquement les documents';

  @override
  String get settingsAutoDownloadDocumentsDescription =>
      'S’applique lorsque ce chat autorise les téléchargements automatiques.';

  @override
  String get settingsAutoDownloadArchives =>
      'Télécharger automatiquement les archives';

  @override
  String get settingsAutoDownloadArchivesDescription =>
      'S’applique lorsque ce chat autorise les téléchargements automatiques.';

  @override
  String get settingsAutoDownloadScopeAlways => 'Toujours';

  @override
  String get settingsAutoDownloadScopeTrustedContacts =>
      'Uniquement pour les contacts de confiance.';

  @override
  String get emailEncryptionBetaLabel => 'Chiffrement des e-mails';

  @override
  String get emailEncryptionBetaChip => 'Expérimental';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return 'Activé pour $address';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return 'Désactivé pour $address';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return 'Désactivé pour $address; clé existante sur cet appareil';
  }

  @override
  String get emailEncryptionBetaEnableAction => 'Activer';

  @override
  String get emailEncryptionBetaDisableAction => 'Désactiver';

  @override
  String get emailEncryptionBetaWarningTitle => 'Chiffrement des e-mails';

  @override
  String get emailEncryptionBetaWarningBody =>
      'Activez ceci uniquement si vous comprenez les clés OpenPGP. Cette configuration de clé est à sens unique : si cet appareil n’a pas encore de clé de chiffrement e-mail, la clé que vous importez ou créez ensuite devient la clé personnelle locale pour ce compte e-mail. Considérez cela comme votre seule chance d’importer votre propre clé privée pour ce compte ; lorsqu’une clé personnelle existe déjà, Axichat utilisera cette clé et ne proposera pas de remplacement ici. Cette bêta peut rendre les e-mails moins pratiques : le chiffrement est opportuniste, tous les e-mails sortants ne seront pas chiffrés, et les e-mails chiffrés sont plus difficiles à utiliser sur plusieurs appareils. Chaque appareil doit importer manuellement la même clé privée, sinon il peut ne pas pouvoir lire les messages chiffrés. Ce réglage ne concerne que les envois d’e-mails. Les envois normaux chat/XMPP n’utilisent pas ce chiffrement OpenPGP des e-mails, sauf si vous envoyez comme e-mail depuis le menu d’appui long du bouton d’envoi ou si vous activez l’envoi par e-mail dans les paramètres de ce chat. Si vous voulez l’expérience e-mail normale, laissez ceci désactivé.';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      'Cet appareil possède déjà une clé e-mail OpenPGP pour ce compte. L’activation utilisera cette clé existante ; Axichat ne proposera pas d’importation ni de remplacement ici. Vous pouvez désactiver la bêta plus tard pour les futurs envois, mais cela ne supprimera ni ne modifiera la clé. Ce réglage ne concerne que les envois d’e-mails. Les envois normaux chat/XMPP n’utilisent pas ce chiffrement OpenPGP des e-mails, sauf si vous envoyez comme e-mail depuis le menu d’appui long du bouton d’envoi ou si vous activez l’envoi par e-mail dans les paramètres de ce chat.';

  @override
  String get emailEncryptionBetaChooseActionTitle =>
      'Choisir la configuration de clé';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      'C’est votre seule chance d’importer votre propre clé privée pour ce compte. Importez maintenant une clé privée OpenPGP ASCII-armored non chiffrée, ou créez une nouvelle clé et enregistrez l’archive exportée.';

  @override
  String get emailEncryptionBetaImportAction => 'Importer une clé';

  @override
  String get emailEncryptionBetaCreateAction => 'Créer une clé';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      'Utilisez une clé privée OpenPGP ASCII-armored non chiffrée. Les clés protégées par phrase secrète et les clés .gpg binaires ne sont pas prises en charge dans cette bêta.';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      'Cette archive contient plusieurs clés privées possibles. Les archives exportées doivent contenir exactement une clé privée par défaut.';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      'Aucune clé privée OpenPGP ASCII-armored trouvée.';

  @override
  String get emailEncryptionBetaImportFailed =>
      'Échec de l’importation de la clé. Les clés protégées par phrase secrète ne sont pas prises en charge dans cette bêta.';

  @override
  String get emailEncryptionBetaExportFailed =>
      'Échec de l’exportation de la clé.';

  @override
  String get emailEncryptionBetaSaveFailed =>
      'L’archive de clé n’a pas été enregistrée.';

  @override
  String get emailEncryptionBetaNoActiveAccount =>
      'Configurez l’e-mail avant d’activer la bêta de chiffrement des e-mails.';

  @override
  String get emailEncryptionBetaActivationSuccess =>
      'La bêta de chiffrement des e-mails est activée sur cet appareil.';

  @override
  String get emailEncryptionBetaDisableSuccess =>
      'La bêta de chiffrement des e-mails est désactivée pour les futurs nouveaux envois.';

  @override
  String get emailEncryptionKeyIdentityWarningTitle =>
      'Confirmer l’identité de la clé';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return 'Cette clé privée ne contient pas l’adresse e-mail active. Empreinte : $fingerprint. Identités : $identities. Continuez uniquement si vous avez vérifié que cette clé appartient au compte actif.';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities =>
      'Aucune identité dans la clé';

  @override
  String get contactEmailEncryptionTitle => 'Clé de chiffrement e-mail';

  @override
  String get contactEmailEncryptionActive => 'Actif';

  @override
  String get contactEmailEncryptionInactiveBetaOff => 'Enregistrée';

  @override
  String get contactEmailEncryptionNoKey =>
      'Ajoutez une clé publique de contact pour chiffrer les futurs nouveaux e-mails lorsque votre bêta de chiffrement des e-mails est activée.';

  @override
  String get contactEmailEncryptionNoActiveAccount =>
      'Configurez l’e-mail avant d’ajouter des clés publiques de contacts.';

  @override
  String get contactEmailEncryptionAddPublicKey => 'Ajouter une clé publique';

  @override
  String get contactEmailEncryptionReplacePublicKey =>
      'Remplacer la clé publique';

  @override
  String get contactEmailEncryptionRemovePublicKey => 'Supprimer la clé';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return 'Supprimer la clé publique enregistrée pour $address ? Les futurs nouveaux e-mails utiliseront le comportement Autocrypt normal.';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return 'Empreinte : $fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle =>
      'Confirmer la clé du contact';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return 'Cette clé publique ne contient pas $address. Empreinte : $fingerprint. Identités : $identities. Continuez uniquement si vous avez vérifié que cette clé appartient à ce contact.';
  }

  @override
  String get contactEmailEncryptionImportSuccess =>
      'Clé publique du contact enregistrée.';

  @override
  String get contactEmailEncryptionRemoveSuccess =>
      'Clé publique du contact supprimée.';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      'Utilisez un seul fichier de clé publique OpenPGP ASCII-armored non chiffré.';

  @override
  String get contactEmailEncryptionImportFailed =>
      'Échec de l’importation de la clé publique du contact.';

  @override
  String get contactEmailEncryptionRemoveFailed =>
      'Échec de la suppression de la clé publique du contact.';

  @override
  String get emailContactsImportTitle => 'Importer des contacts';

  @override
  String get historyCorrectAccountAddress =>
      'Corrigez l’adresse et reconnectez-vous. Les conversations existantes restent associées à leur compte d’origine.';

  @override
  String get historyEmailWindow =>
      'La boîte de réception est vérifiée par lots. Les e-mails envoyés sont vérifiés pour la même période.';

  @override
  String get historyImportPaused => 'Importation en pause.';

  @override
  String get historyChooseSentFolder =>
      'Choisissez le dossier où ce compte conserve les e-mails envoyés. Axichat consulte un seul dossier pour les envois. Vous pourrez en changer.';

  @override
  String get historyIndexingSent => 'Vérification des dates des envois';

  @override
  String get historyImportingSent => 'Importation des e-mails envoyés';

  @override
  String get historyWindowComplete => 'Période traitée';

  @override
  String historyInboxCount(int n, int limit) {
    return 'Réception : $n vérifiés sur un maximum de $limit';
  }

  @override
  String historySentCount(int n, int total) {
    return 'Envois : $n vérifiés sur $total';
  }

  @override
  String historySentSince(String date) {
    return 'Envoyés depuis le $date';
  }

  @override
  String historyAddedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n messages importés',
      one: '1 message importé',
    );
    return '$_temp0';
  }

  @override
  String historyUnplacedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n e-mails ignorés',
      one: '1 e-mail ignoré',
    );
    return '$_temp0';
  }

  @override
  String get historyImportTitle => 'Importer l’historique des messages';

  @override
  String get historyImportDescription =>
      'Choisissez un compte et le nombre d’entrées à vérifier, en commençant par les plus récentes disponibles.';

  @override
  String get historyImportLimit => 'Messages par importation';

  @override
  String get historyImportUnavailable => 'Compte indisponible';

  @override
  String get historyImportQueued => 'En attente';

  @override
  String get historyImportChecking => 'Vérification du serveur';

  @override
  String get historyImportSaving => 'Enregistrement sur cet appareil';

  @override
  String get historyImportMore => 'Un historique plus ancien est disponible';

  @override
  String get historyImportEmpty => 'Aucune entrée plus ancienne';

  @override
  String get historyImportExhausted => 'Début de l’archive atteint';

  @override
  String get historyImportFailed =>
      'Importation interrompue. Vous pouvez reprendre depuis la dernière page enregistrée.';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return '$checked entrées vérifiées sur $limit maximum · $added ajoutées';
  }

  @override
  String get emailHistoryImportTitle => 'Importer l’historique e-mail';

  @override
  String get emailHistoryImportBannerBody =>
      'Si cette boîte aux lettres contient déjà des e-mails, importez-les sur cet appareil. Gardez l’app ouverte jusqu’à la fin de l’importation. Les grandes boîtes aux lettres peuvent prendre un certain temps.';

  @override
  String get emailHistoryImportBannerAction => 'Importer';

  @override
  String get emailHistoryImportBannerRetry => 'Réessayer';

  @override
  String get emailHistoryImportBannerDismiss => 'Pas maintenant';

  @override
  String get emailHistoryImportCompletedTitle =>
      'Vérification de l’historique e-mail terminée';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat a terminé la recherche d’anciens e-mails et ajouté ce qui était disponible. S’il manque encore des e-mails, relancez-la depuis $location.';
  }

  @override
  String get emailHistoryImportFailedTitle =>
      'L’import e-mail n’est pas terminé';

  @override
  String get emailHistoryImportFailedBody =>
      'L’importation n’a pas pu se terminer. Vérifiez la connexion, gardez l’app ouverte et réessayez.';

  @override
  String get emailHistoryImportStartedMessage =>
      'Importation de l’historique e-mail démarrée.';

  @override
  String get emailHistoryImportFailedMessage =>
      'Impossible de démarrer l’importation de l’historique e-mail.';

  @override
  String get emailContactsImportSubtitle =>
      'CSVs Gmail, Outlook, Yahoo ou vCards.';

  @override
  String get emailContactsImportFileAccessError =>
      'Impossible d’accéder au fichier sélectionné.';

  @override
  String get emailContactsImportAction => 'Importer';

  @override
  String get emailContactsImportFormatLabel => 'Type';

  @override
  String get emailContactsImportFileLabel => 'Fichier';

  @override
  String get emailContactsImportNoFile => 'Aucun fichier sélectionné';

  @override
  String get emailContactsImportChooseFile => 'Choisir un fichier';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => 'CSV générique';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts =>
      'Aucun contact valide trouvé.';

  @override
  String get emailContactsImportAccountRequired =>
      'Configurez l’e-mail avant d’importer des contacts.';

  @override
  String get emailContactsImportEmptyFile => 'Le fichier sélectionné est vide.';

  @override
  String get emailContactsImportReadFailure => 'Impossible de lire ce fichier.';

  @override
  String get emailContactsImportFileTooLarge =>
      'Ce fichier est trop volumineux pour être importé.';

  @override
  String get emailContactsImportUnsupportedFile =>
      'Type de fichier non pris en charge.';

  @override
  String get emailContactsImportNoContacts =>
      'Aucun contact trouvé dans ce fichier.';

  @override
  String get emailContactsImportTooManyContacts =>
      'Ce fichier contient trop de contacts à importer.';

  @override
  String get emailContactsImportFailed => 'Échec de l’importation.';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return 'Contacts importés : $imported. $duplicates doublons, $invalid invalides, $failed échecs.';
  }

  @override
  String get fanOutErrorNoRecipients =>
      'Sélectionnez au moins un destinataire.';

  @override
  String get fanOutErrorResolveFailed =>
      'Impossible de résoudre les destinataires.';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return 'Trop de destinataires (max $max).';
  }

  @override
  String get fanOutErrorEmptyMessage =>
      'Ajoutez un message ou une pièce jointe avant l’envoi.';

  @override
  String get emailForwardingGuideTitle => 'Transférer les e-mails existants';

  @override
  String get emailForwardingGuideSubtitle =>
      'Transférez des e-mails depuis Gmail, Outlook ou tout autre fournisseur.';

  @override
  String get emailForwardingWelcomeTitle => 'Bienvenue sur Axichat';

  @override
  String get emailForwardingGuideIntro =>
      'Recevez les messages transférés à votre adresse Axichat. Le transfert ne synchronise pas la boîte d’origine et ne permet pas d’envoyer depuis cette adresse.';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle =>
      'Configurer le transfert';

  @override
  String get emailForwardingGuideAddressHint =>
      'Saisissez cette adresse dans les paramètres de transfert de votre fournisseur.';

  @override
  String get emailForwardingGuideAddressFallback =>
      'Votre adresse Axichat apparaîtra ici.';

  @override
  String get emailForwardingGuideLinksTitle =>
      'Cela doit être fait dans votre client de messagerie existant. Votre fournisseur devrait avoir des instructions. Si vous utilisez Gmail ou Outlook, voici leurs guides :';

  @override
  String get emailForwardingGuideLinksSubtitle =>
      'Consultez l’aide de votre fournisseur, ou commencez ici :';

  @override
  String get emailForwardingWelcomeSetupFrom =>
      'Configurer le transfert depuis :';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      'Si vous utilisez un autre fournisseur, son site web devrait aussi proposer des instructions.';

  @override
  String get emailForwardingGuideNotificationsTitle =>
      'Notifications de messages';

  @override
  String get emailForwardingGuideSettingsHint =>
      'Cela peut être fait plus tard dans les paramètres.';

  @override
  String get emailForwardingGuideSkipLabel => 'Ignorer pour l’instant';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => 'Choisir le texte à ajouter';

  @override
  String get notificationChannelMessages => 'Canal des messages';

  @override
  String get notificationNewMessageTitle => 'Nouveau message';

  @override
  String get notificationNewEmailTitle => 'Nouvel e-mail';

  @override
  String get notificationOpenAction => 'Ouvrir la notification';

  @override
  String get notificationAttachmentLabel => 'Pièce jointe';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return 'Pièce jointe : $filename';
  }

  @override
  String get notificationReactionFallback => 'Nouvelle réaction';

  @override
  String notificationReactionLabel(String reaction) {
    return 'Réaction : $reaction';
  }

  @override
  String get notificationWebxdcFallback => 'Nouvelle mise à jour';

  @override
  String get notificationBackgroundConnectionDisabledTitle =>
      'Connexion en arrière-plan désactivée';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android a bloqué le service de messagerie d\'Axichat. Réactivez les autorisations d\'overlay et d\'optimisation de la batterie pour rétablir la messagerie en arrière-plan.';

  @override
  String get calendarReminderDeadlineNow => 'Échéance maintenant';

  @override
  String calendarReminderDueIn(Object duration) {
    return 'Échéance dans $duration';
  }

  @override
  String get calendarReminderStartingNow => 'Commence maintenant';

  @override
  String calendarReminderStartsIn(Object duration) {
    return 'Commence dans $duration';
  }

  @override
  String get calendarReminderHappeningToday => 'Aujourd\'hui';

  @override
  String calendarReminderIn(Object duration) {
    return 'Dans $duration';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '$count jour',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count heures',
      one: '$count heure',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min',
      one: '$count min',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => 'Exporter le calendrier';

  @override
  String get calendarBackupCalendar => 'Sauvegarder le calendrier';

  @override
  String get calendarImportCalendar => 'Importer le calendrier';

  @override
  String get calendarSyncStatusSyncing => 'Synchronisation...';

  @override
  String get calendarSyncStatusFailed => 'Échec de la synchronisation';

  @override
  String get calendarSyncStatusSynced => 'Synchronisé';

  @override
  String get calendarSyncStatusIdle => 'Pas encore synchronisé';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return 'Diviser la tâche à $time';
  }

  @override
  String get calendarSplitSelectTime => 'Sélectionner l\'heure de division';

  @override
  String get calendarTaskMarkIncomplete => 'Marquer comme incomplète';

  @override
  String get calendarTaskCompleteAction => 'Terminer';

  @override
  String get calendarTaskMarkComplete => 'Marquer comme terminée';

  @override
  String get calendarTaskRemoveImportant => 'Retirer le marqueur important';

  @override
  String get calendarTaskMarkImportant => 'Marquer comme important';

  @override
  String get calendarTaskRemoveUrgent => 'Retirer le marqueur urgent';

  @override
  String get calendarTaskMarkUrgent => 'Marquer comme urgent';

  @override
  String get calendarDeselectTask => 'Désélectionner la tâche';

  @override
  String get calendarAddTaskToSelection => 'Ajouter la tâche à la sélection';

  @override
  String get calendarSelectTask => 'Sélectionner la tâche';

  @override
  String get calendarDeselectAllRepeats =>
      'Désélectionner toutes les répétitions';

  @override
  String get calendarAddAllRepeats => 'Ajouter toutes les répétitions';

  @override
  String get calendarSelectAllRepeats => 'Sélectionner toutes les répétitions';

  @override
  String get calendarAddToSelection => 'Ajouter à la sélection';

  @override
  String get calendarSelectAllTasks => 'Sélectionner toutes les tâches';

  @override
  String get calendarExitSelectionMode => 'Quitter le mode de sélection';

  @override
  String get calendarSplitTask => 'Diviser la tâche';

  @override
  String get calendarCopyTemplate => 'Copier le modèle';

  @override
  String calendarTaskAddedMessage(Object title) {
    return 'Tâche \"$title\" ajoutée';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tâches ajoutées',
      one: '# tâche ajoutée',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return 'Tâche \"$title\" supprimée';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tâches supprimées',
      one: '# tâche supprimée',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => 'Tâche supprimée';

  @override
  String get calendarDeadlinePlaceholder => 'Définir une échéance (optionnel)';

  @override
  String get calendarTaskDescriptionHint => 'Description (optionnelle)';

  @override
  String get calendarTaskLocationHint => 'Lieu (optionnel)';

  @override
  String get calendarPickDateLabel => 'Choisir la date';

  @override
  String get calendarPickTimeLabel => 'Choisir l\'heure';

  @override
  String get calendarReminderLabel => 'Rappel';

  @override
  String get calendarEditDayEventTitle => 'Modifier l\'événement du jour';

  @override
  String get calendarNewDayEventTitle => 'Nouvel événement du jour';

  @override
  String get commonAdd => 'Ajouter';

  @override
  String get commonTitle => 'Titre';

  @override
  String get calendarShareUnavailable =>
      'Le partage du calendrier n\'est pas disponible.';

  @override
  String get calendarShareAvailability => 'Partager la disponibilité';

  @override
  String get calendarShortcutUndo => 'Ctrl/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Ctrl/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip ($shortcut)';
  }

  @override
  String get calendarDragCanceled => 'Glisser annulé';

  @override
  String get calendarDensity => 'Densité du calendrier';

  @override
  String get calendarZoomLabelCompact => 'Condensé';

  @override
  String get calendarZoomLabelComfort => 'Confort';

  @override
  String get calendarZoomLabelExpanded => 'Étendu';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '${minutes}m';
  }

  @override
  String get calendarGuestModeNotice =>
      'Mode invité - les tâches sont enregistrées uniquement sur cet appareil';

  @override
  String get calendarGuestTryAction => 'Essayer le calendrier invité';

  @override
  String get calendarGuestSignUpToSync => 'S\'inscrire pour synchroniser';

  @override
  String get calendarGuestExportNoData =>
      'Aucune donnée de calendrier à exporter.';

  @override
  String get calendarGuestExportTitle => 'Exporter le calendrier invité';

  @override
  String get calendarGuestExportShareSubject =>
      'Export du calendrier invité Axichat';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Export du calendrier invité Axichat ($format)';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return 'Échec de l\'export du calendrier : $error';
  }

  @override
  String get calendarGuestImportTitle => 'Importer le calendrier';

  @override
  String get calendarGuestImportWarningMessage =>
      'L\'importation fusionnera les données et remplacera les éléments correspondants dans votre calendrier actuel. Continuer ?';

  @override
  String get calendarGuestImportConfirmLabel => 'Importer';

  @override
  String get calendarGuestImportFileAccessError =>
      'Impossible d\'accéder au fichier sélectionné.';

  @override
  String get calendarGuestImportNoData =>
      'Aucune donnée de calendrier détectée dans le fichier sélectionné.';

  @override
  String get calendarGuestImportFailed =>
      'L\'importation n\'a pas pu appliquer les modifications.';

  @override
  String get calendarGuestImportSuccess => 'Données de calendrier importées.';

  @override
  String get calendarGuestImportNoTasks =>
      'Aucune tâche détectée dans le fichier sélectionné.';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tâches',
      one: '# tâche',
    );
    return 'Importé $_temp0.';
  }

  @override
  String calendarGuestImportError(Object error) {
    return 'Échec de l\'importation : $error';
  }

  @override
  String get blocklistEmpty => 'Personne bloqué';

  @override
  String get chatMessageSubjectLabel => 'Objet';

  @override
  String get chatMessageRecipientsLabel => 'Destinataires';

  @override
  String get chatMessageAlsoSentToLabel => 'Également envoyé à';

  @override
  String chatMessageFromLabel(Object sender) {
    return 'De $sender';
  }

  @override
  String get chatMessageReactionsLabel => 'Réactions';

  @override
  String get commonClearSelection => 'Effacer la sélection';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sélectionnés',
      one: '$count sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'Empreinte OMEMO de l’appareil';

  @override
  String get profileFingerprintUnavailable => 'Empreinte indisponible';

  @override
  String get axiVersionCurrentFeatures => 'Fonctionnalités actuelles :';

  @override
  String get axiVersionCurrentFeaturesList => 'Messagerie, présence';

  @override
  String get axiVersionComingNext => 'À venir :';

  @override
  String get axiVersionComingNextList => 'Chat de groupe, multimédia';

  @override
  String get commonMoreOptions => 'Plus d\'options';

  @override
  String get commonAreYouSure => 'Êtes-vous sûr ?';

  @override
  String get commonAll => 'Tous';

  @override
  String get languageSystem => 'Système';

  @override
  String get languageEnglish => 'Anglais';

  @override
  String get languageGerman => 'Allemand';

  @override
  String get languageSpanish => 'Espagnol';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageChineseSimplified => 'Chinois simplifié';

  @override
  String get languageChineseHongKong => 'Chinois (Hong Kong)';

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
  String get transferStageSelecting => 'Choisir la destination';

  @override
  String get transferStageReading => 'Lecture';

  @override
  String get transferStageDecoding => 'Décodage';

  @override
  String get transferStagePreparing => 'Préparation';

  @override
  String get transferStageEncoding => 'Encodage';

  @override
  String get transferStageWriting => 'Écriture';

  @override
  String get transferCancelled => 'Annulé';

  @override
  String get transferSaved => 'Enregistré';

  @override
  String get transferReplaceTitle => 'Remplacer le fichier existant ?';

  @override
  String transferReplaceMessage(String path) {
    return 'Le contenu actuel de ce fichier sera définitivement perdu.\n$path';
  }

  @override
  String get transferReplace => 'Remplacer';

  @override
  String get transferOpenFolder => 'Ouvrir le dossier';

  @override
  String get transferOpenFailed =>
      'Impossible d’ouvrir le fichier enregistré ou le dossier.';

  @override
  String transferOpenInFiles(String filename) {
    return 'Ouvrez le fichier dans Fichiers.\n$filename';
  }

  @override
  String get transferFailed => 'Impossible d’enregistrer';

  @override
  String get calendarImportFormatsDescription =>
      'Importez un calendrier .ics ou restaurez une sauvegarde Axichat .json.';

  @override
  String get calendarExportIcsDescription =>
      'Pour utiliser dans d’autres applications de calendrier.';

  @override
  String get calendarBackupJsonDescription =>
      'Sauvegarde Axichat plus complète à restaurer ici.';

  @override
  String get calendarTransferNoDataExport =>
      'Aucune donnée de calendrier disponible pour l’exportation.';

  @override
  String get calendarTransferExportSubject =>
      'Exportation du calendrier Axichat';

  @override
  String calendarTransferExportText(String format) {
    return 'Exportation du calendrier Axichat ($format)';
  }

  @override
  String get calendarTransferExportReady => 'Export enregistré.';

  @override
  String calendarTransferExportFailed(String error) {
    return 'Échec de l’exportation du calendrier : $error';
  }

  @override
  String get calendarTransferImportWarning =>
      'L’importation ajoute de nouveaux éléments et applique les modifications enregistrées aux éléments correspondants. Ceux-ci peuvent être mis à jour ou supprimés.';

  @override
  String get calendarTransferImportConfirm => 'Importer';

  @override
  String get calendarTransferFileAccessFailed =>
      'Impossible d’accéder au fichier sélectionné.';

  @override
  String get calendarTransferNoDataImport =>
      'Aucune donnée de calendrier détectée dans le fichier sélectionné.';

  @override
  String get calendarTransferImportFailed =>
      'Impossible d’appliquer les changements de l’importation.';

  @override
  String get calendarTransferImportSuccess =>
      'Données de calendrier importées.';

  @override
  String get calendarTransferNoTasksDetected =>
      'Aucune tâche détectée dans le fichier sélectionné.';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Importé $count tâche$_temp0.';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return 'Échec de l’importation : $error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => 'Fenêtres de disponibilité';

  @override
  String get calendarAvailabilityWindowsSubtitle =>
      'Définissez les plages horaires que vous souhaitez partager.';

  @override
  String get calendarAvailabilityWindowsLabel => 'Fenêtres';

  @override
  String get calendarAvailabilityNoWindows => 'Aucune fenêtre pour le moment.';

  @override
  String get calendarAvailabilityWindowLabel => 'Fenêtre';

  @override
  String get calendarAvailabilitySummaryLabel => 'Résumé';

  @override
  String get calendarAvailabilitySummaryHint => 'Libellé facultatif';

  @override
  String get calendarAvailabilityNotesLabel => 'Remarques';

  @override
  String get calendarAvailabilityNotesHint => 'Détails facultatifs';

  @override
  String get calendarAvailabilityAddWindow => 'Ajouter une fenêtre';

  @override
  String get calendarAvailabilitySaveWindows => 'Enregistrer les fenêtres';

  @override
  String get calendarAvailabilityEmptyWindowsError =>
      'Ajoutez au moins une fenêtre de disponibilité.';

  @override
  String get calendarAvailabilityInvalidRangeError =>
      'Vérifiez les plages avant d’enregistrer.';

  @override
  String get calendarTaskShareTitle => 'Partager la tâche';

  @override
  String get calendarTaskShareSubtitle => 'Envoyez cette tâche à un chat.';

  @override
  String get calendarTaskShareTarget => 'Partager avec';

  @override
  String get calendarTaskShareMissingChats => 'Aucun chat disponible.';

  @override
  String get calendarTaskShareMissingRecipient =>
      'Sélectionnez un chat avec lequel partager.';

  @override
  String get calendarTaskShareServiceUnavailable =>
      'Le partage de calendrier n’est pas disponible.';

  @override
  String get calendarTaskShareSendFailed => 'Échec du partage de la tâche.';

  @override
  String get calendarTaskShareSuccess => 'Tâche partagée.';

  @override
  String get commonTimeJustNow => 'À l’instant';

  @override
  String commonTimeMinutesAgo(int count) {
    return 'Il y a $count min';
  }

  @override
  String commonTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Il y a $count heure$_temp0';
  }

  @override
  String commonTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Il y a $count jour$_temp0';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Il y a $count semaine$_temp0';
  }

  @override
  String get commonTimeMonthsAgo => 'Il y a des mois';

  @override
  String get connectivityStatusConnected => 'Connecté';

  @override
  String get connectivityStatusConnecting => 'Connexion…';

  @override
  String get connectivityStatusNotConnected => 'Non connecté.';

  @override
  String get connectivityStatusFailed => 'Échec de la connexion.';

  @override
  String get commonShare => 'Partager';

  @override
  String get commonRecipients => 'Destinataires';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => 'propriétaire';

  @override
  String commonDurationMinutes(int count) {
    return '$count min';
  }

  @override
  String commonDurationHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return '$count heure$_temp0';
  }

  @override
  String commonDurationMinutesShort(int count) {
    return '$count min';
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
  String get calendarAvailabilityShareTitle => 'Partager la disponibilité';

  @override
  String get calendarAvailabilityShareSubtitle =>
      'Choisissez une plage, modifiez libre/occupé, puis partagez.';

  @override
  String get calendarAvailabilityShareChatSubtitle =>
      'Choisissez une plage, modifiez libre/occupé, puis partagez dans ce chat.';

  @override
  String get calendarAvailabilityShareRangeLabel => 'Plage';

  @override
  String get calendarAvailabilityShareEditHint =>
      'Touchez pour scinder, faites glisser pour redimensionner ou basculez libre/occupé.';

  @override
  String get calendarAvailabilityShareSavePreset =>
      'Enregistrer comme préréglage';

  @override
  String get calendarAvailabilitySharePresetNameTitle =>
      'Enregistrer la feuille libre/occupé';

  @override
  String get calendarAvailabilitySharePresetNameLabel => 'Nom';

  @override
  String get calendarAvailabilitySharePresetNameHint => 'Horaires de l’équipe';

  @override
  String get calendarAvailabilitySharePresetNameMissing =>
      'Saisissez un nom pour enregistrer cette feuille.';

  @override
  String get calendarAvailabilityShareInvalidRange =>
      'Sélectionnez une plage valide à partager.';

  @override
  String get calendarAvailabilityShareMissingJid =>
      'Le partage de calendrier n’est pas disponible.';

  @override
  String get calendarAvailabilityShareRecipientsRequired =>
      'Sélectionnez au moins un destinataire.';

  @override
  String get calendarAvailabilityShareMissingChats => 'Aucun chat disponible.';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable =>
      'La disponibilité ne peut pas être envoyée aux notes.';

  @override
  String get calendarAvailabilityShareSuccess => 'Disponibilité partagée.';

  @override
  String get calendarAvailabilityShareFailed =>
      'Échec du partage de la disponibilité.';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      'Le fuseau horaire de ce calendrier n’a pas pu être résolu. Rien n’a été envoyé.';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime =>
      'La disponibilité ne peut être partagée qu’avec des dates et heures absolues.';

  @override
  String get calendarAvailabilitySharePartialFailure =>
      'Certaines partages n’ont pas pu être envoyés.';

  @override
  String get calendarAvailabilitySharePresetLabel => 'Feuilles récentes';

  @override
  String get calendarAvailabilitySharePresetEmpty =>
      'Pas encore de feuilles récentes.';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return 'Partagé $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty =>
      'Aucun intervalle de disponibilité.';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return 'et $count de plus';
  }

  @override
  String get calendarTaskTitleRequired =>
      'Saisissez un titre de tâche avant de continuer.';

  @override
  String calendarTaskTitleTooLong(int max) {
    return 'Le titre de la tâche est trop long. Utilisez moins de $max caractères.';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return 'Les titres de tâches sont limités à $max caractères. Raccourcissez ce texte ou déplacez les détails dans la description avant d’enregistrer.';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit caractères';
  }

  @override
  String get axiVersionWelcomeTitle => 'Bienvenue sur Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle =>
      'Synchronisation du calendrier';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      'Instantane du calendrier indisponible. Exportez le JSON du calendrier depuis un autre appareil et importez-le ici pour le restaurer.';

  @override
  String get calendarSyncWarningArchiveTitle => 'Synchronisation du calendrier';

  @override
  String get calendarSyncWarningArchiveMessage =>
      'La synchronisation de l\'historique du calendrier est incomplete. Axichat reessaiera automatiquement.';

  @override
  String commonLabelValue(String label, String value) {
    return '$label : $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => 'Heure demandée';

  @override
  String get calendarAvailabilityShareFallback => 'Disponibilité partagée';

  @override
  String get calendarAvailabilityRequestFallback => 'Demande de disponibilité';

  @override
  String get calendarAvailabilityResponseAcceptedFallback =>
      'Disponibilité acceptée';

  @override
  String get calendarAvailabilityResponseDeclinedFallback =>
      'Disponibilité refusée';

  @override
  String get calendarFreeBusyFree => 'Libre';

  @override
  String get calendarFreeBusyBusy => 'Occupé';

  @override
  String get calendarFreeBusyTentative => 'Provisoire';

  @override
  String get calendarFreeBusyEditTitle => 'Modifier la disponibilite';

  @override
  String get calendarFreeBusyEditSubtitle =>
      'Ajustez la plage horaire et le statut.';

  @override
  String get calendarFreeBusyToggleLabel => 'Libre/Occupe';

  @override
  String get calendarFreeBusySplitLabel => 'Scinder';

  @override
  String get calendarFreeBusySplitTooltip => 'Scinder le segment';

  @override
  String get calendarFreeBusyMarkFree => 'Marquer comme libre';

  @override
  String get calendarFreeBusyMarkBusy => 'Marquer comme occupe';

  @override
  String get calendarFreeBusyRangeLabel => 'Plage';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday, $day';
  }

  @override
  String get calendarFragmentChecklistLabel => 'Liste de controle';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return 'Liste de controle : $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return 'Liste de controle : $summary et $count de plus';
  }

  @override
  String get calendarFragmentRemindersLabel => 'Rappels';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return 'Debut : $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return 'Echeance : $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return 'Rappels : $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => 'Evenement sans titre';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (Evenement de jour : $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (Fenetre : $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => 'Chemin critique';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return 'Chemin critique : $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total termine';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (Chemin critique : $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (Disponibilite : $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return 'Disponibilite : $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count de plus';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value %';
  }

  @override
  String get commonStart => 'Debut';

  @override
  String get commonEnd => 'Fin';

  @override
  String get commonSelectStart => 'Selectionner le debut';

  @override
  String get commonSelectEnd => 'Selectionner la fin';

  @override
  String get commonTimeLabel => 'Heure';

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
    return '$head et $tail';
  }

  @override
  String get calendarAlarmsTitle => 'Alarmes';

  @override
  String get calendarAlarmsHelper =>
      'Les rappels sont exportes comme alarmes d’affichage.';

  @override
  String get calendarAlarmsEmpty => 'Aucune alarme pour le moment';

  @override
  String get calendarAlarmAddTooltip => 'Ajouter une alarme';

  @override
  String get calendarAlarmRemoveTooltip => 'Supprimer l’alarme';

  @override
  String calendarAlarmItemLabel(int index) {
    return 'Alarme $index';
  }

  @override
  String get calendarAlarmActionLabel => 'Type d’action';

  @override
  String get calendarAlarmActionDisplay => 'Affichage';

  @override
  String get calendarAlarmActionAudio => 'Son';

  @override
  String get calendarAlarmActionEmail => 'E-mail';

  @override
  String get calendarAlarmActionProcedure => 'Procédure d’alarme';

  @override
  String get calendarAlarmActionProcedureHelper =>
      'Les actions des alarmes de procedure ne sont pas importees.';

  @override
  String get calendarAlarmTriggerLabel => 'Declencheur';

  @override
  String get calendarAlarmTriggerRelative => 'Relatif';

  @override
  String get calendarAlarmTriggerAbsolute => 'Absolu';

  @override
  String get calendarAlarmAbsolutePlaceholder => 'Choisir la date et l’heure';

  @override
  String get calendarAlarmRelativeToLabel => 'Par rapport a';

  @override
  String get calendarAlarmRelativeToStart => 'Debut';

  @override
  String get calendarAlarmRelativeToEnd => 'Fin';

  @override
  String get calendarAlarmDirectionLabel => 'Sens';

  @override
  String get calendarAlarmDirectionBefore => 'Avant';

  @override
  String get calendarAlarmDirectionAfter => 'Apres';

  @override
  String get calendarAlarmOffsetLabel => 'Decalage';

  @override
  String get calendarAlarmOffsetHint => 'Quantite';

  @override
  String get calendarAlarmRepeatLabel => 'Repeter';

  @override
  String get calendarAlarmRepeatCountHint => 'Fois';

  @override
  String get calendarAlarmRepeatEveryLabel => 'Chaque';

  @override
  String get calendarAlarmRecipientsLabel => 'Destinataires';

  @override
  String get calendarAlarmRecipientAddressHint => 'Ajouter un e-mail';

  @override
  String get calendarAlarmRecipientNameHint => 'Nom (facultatif)';

  @override
  String get calendarAlarmRecipientRemoveTooltip => 'Supprimer le destinataire';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => 'Confirme';

  @override
  String get calendarAlarmUnitMinutes => 'min';

  @override
  String get calendarAlarmUnitHours => 'Heures';

  @override
  String get calendarAlarmUnitDays => 'Jours';

  @override
  String get calendarAlarmUnitWeeks => 'Semaines';

  @override
  String get taskShareTitleFallback => 'Tache sans titre';

  @override
  String taskShareTitleLabel(String title) {
    return 'Tache \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return 'Tache \"$title\" ($qualifiers)';
  }

  @override
  String get taskShareQualifierDone => 'terminee';

  @override
  String get taskSharePriorityImportant => 'importante';

  @override
  String get taskSharePriorityUrgent => 'urgente';

  @override
  String get taskSharePriorityCritical => 'critique';

  @override
  String taskShareLocationClause(String location) {
    return ' a $location';
  }

  @override
  String get taskShareScheduleNoTime => ' sans horaire defini';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' le $date de $startTime a $endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' de $startDateTime a $endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' le $date a $time pour $duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' le $date a $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' se termine $dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' un jour sur deux';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: 'jour',
    );
    return ' chaque $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours ouvres',
      one: 'jour ouvre',
    );
    return ' chaque $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semaines',
      one: 'semaine',
    );
    return ' chaque $_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mois',
      one: 'mois',
    );
    return ' chaque $_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' un an sur deux';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ans',
      one: 'an',
    );
    return ' chaque $_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' le $days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' jusqu’au $date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' pour $count occurrences';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return ', a rendre avant $dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' Notes : $notes.';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' Modifications : $changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return 'deplacer a $dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return 'pendant $duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return 'se termine a $dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return 'priorite $priority';
  }

  @override
  String get taskShareOverrideCancelled => 'annulee';

  @override
  String get taskShareOverrideDone => 'terminee';

  @override
  String taskShareOverrideRenameTo(String title) {
    return 'renommer en \"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return 'notes « $notes »';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return 'lieu \"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => 'aucun changement';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return 'Le $dateTime : $actions';
  }

  @override
  String get calendarTaskCopiedToClipboard =>
      'Tache copiee dans le presse-papiers';

  @override
  String get calendarTaskSplitRequiresSchedule =>
      'La tache doit etre planifiee pour etre divisee.';

  @override
  String get calendarTaskSplitTooShort =>
      'La tache est trop courte pour etre divisee.';

  @override
  String get calendarTaskSplitUnable =>
      'Impossible de diviser la tache a ce moment-la.';

  @override
  String get calendarDayEventsLabel => 'Evenements du jour';

  @override
  String get calendarCompletedLabel => 'Termine';

  @override
  String get calendarDeadlineDueToday => 'A rendre aujourd\'hui';

  @override
  String get calendarDeadlineDueTomorrow => 'A rendre demain';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_taches';

  @override
  String get chatTaskViewTitle => 'Details de la tache';

  @override
  String get chatTaskViewSubtitle => 'Pièce jointe de calendrier.';

  @override
  String get chatTaskViewPreviewLabel => 'Apercu';

  @override
  String get chatTaskViewActionsLabel => 'Actions de la tache';

  @override
  String get chatTaskViewCopyLabel => 'Copier dans le calendrier';

  @override
  String get chatTaskCopyTitle => 'Copier la tache';

  @override
  String get chatTaskCopySubtitle =>
      'Choisissez les calendriers qui doivent la recevoir.';

  @override
  String get chatTaskCopyPreviewLabel => 'Apercu';

  @override
  String get chatTaskCopyCalendarsLabel => 'Calendriers';

  @override
  String get chatTaskCopyPersonalLabel => 'Ajouter au calendrier personnel';

  @override
  String get chatTaskCopyChatLabel => 'Ajouter au calendrier du chat';

  @override
  String get chatTaskCopyConfirmLabel => 'Copier';

  @override
  String get chatTaskCopyMissingSelectionMessage =>
      'Selectionnez au moins un calendrier.';

  @override
  String get chatCriticalPathCopyTitle => 'Copier le chemin critique';

  @override
  String get chatCriticalPathCopySubtitle =>
      'Choisissez les calendriers qui doivent la recevoir.';

  @override
  String get chatCriticalPathCopyPreviewLabel => 'Apercu';

  @override
  String get chatCriticalPathCopyCalendarsLabel => 'Calendriers';

  @override
  String get chatCriticalPathCopyPersonalLabel =>
      'Ajouter au calendrier personnel';

  @override
  String get chatCriticalPathCopyChatLabel => 'Ajouter au calendrier du chat';

  @override
  String get chatCriticalPathCopyConfirmLabel => 'Copier';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage =>
      'Selectionnez au moins un calendrier.';

  @override
  String get chatCriticalPathCopyUnavailableMessage =>
      'Le calendrier est indisponible.';

  @override
  String get chatCriticalPathCopySuccessMessage => 'Chemin critique copie.';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => 'Messages affiches';

  @override
  String get chatFilterDirectOnlyLabel => 'Direct seulement';

  @override
  String get chatFilterAllLabel => 'Tous';

  @override
  String get calendarFragmentTaskLabel => 'Tache';

  @override
  String get calendarFragmentDayEventLabel => 'Evenement de jour';

  @override
  String get calendarFragmentFreeBusyLabel => 'Libre/occupe';

  @override
  String get calendarFragmentAvailabilityLabel => 'Disponibilite';

  @override
  String get calendarFragmentScheduledLabel => 'Planifie';

  @override
  String get calendarFragmentDueLabel => 'A rendre';

  @override
  String get calendarFragmentUntitledLabel => 'Sans titre';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'et $count de plus',
      one: 'et 1 de plus',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => ': ';

  @override
  String get commonUnknownLabel => 'Inconnu';

  @override
  String get commonYesLabel => 'Oui';

  @override
  String get commonNoLabel => 'Non';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => 'Adresse de l expediteur';

  @override
  String get chatMessageEncrypted => 'Message chiffré';

  @override
  String get chatMessageUnencrypted => 'Message non chiffré';

  @override
  String get chatMessageDetailsMetadataLabel => 'Metadonnees du message';

  @override
  String get chatMessageDetailsHeadersLabel => 'En-tetes bruts';

  @override
  String get chatMessageDetailsHeadersActionLabel => 'Voir les en-tetes';

  @override
  String get chatMessageDetailsHeadersNote =>
      'Les en-tetes sont charges depuis le message RFC822 original.';

  @override
  String get chatMessageDetailsHeadersLoadingLabel =>
      'Chargement des en-tetes...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel =>
      'En-tetes indisponibles.';

  @override
  String get chatMessageDetailsDebugDumpLabel => 'Vidage de debogage Delta';

  @override
  String get chatMessageDetailsDebugDumpActionLabel =>
      'Voir le vidage de debogage';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      'Affiche les champs stockes par Axichat et la charge du message analysee par Delta. Ce n est pas la source MIME brute complete.';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel =>
      'Chargement du vidage de debogage...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel =>
      'Vidage de debogage indisponible.';

  @override
  String get chatMessageDetailsStanzaIdLabel => 'ID de stanza';

  @override
  String get chatMessageDetailsOriginIdLabel => 'ID d origine';

  @override
  String get chatMessageDetailsOccupantIdLabel => 'ID d occupant';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'ID de compte Delta';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'ID de message Delta';

  @override
  String get chatMessageDetailsLocalIdLabel => 'ID de message local';

  @override
  String get chatCalendarFragmentShareDeniedMessage =>
      'Les cartes de calendrier sont desactivees pour votre role dans ce salon.';

  @override
  String get chatAvailabilityRequestAccountMissingMessage =>
      'Les demandes de disponibilite ne sont pas disponibles pour le moment.';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage =>
      'La disponibilite n est pas disponible pour les chats email.';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage =>
      'L heure demandee pour la disponibilite est invalide.';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage =>
      'Calendrier indisponible.';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      'Le calendrier du chat est indisponible.';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => 'Heure demandee';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => 'CC';

  @override
  String get chatEmailDeliveryInfoLabel => 'Envoi des e-mails';

  @override
  String get chatInviteRoomFallbackLabel => 'chat de groupe';

  @override
  String get chatInviteBodyLabel => 'Vous avez ete invite a un chat de groupe';

  @override
  String get chatInviteRevokedLabel => 'Invitation revoquee';

  @override
  String get chatInviteAcceptedLabel => 'Invitation acceptee';

  @override
  String chatInviteActionLabel(String roomName) {
    return 'Rejoindre \'$roomName\'';
  }

  @override
  String get chatInviteActionFallbackLabel => 'Rejoindre';

  @override
  String get chatInviteConfirmTitle => 'Accepter l invitation ?';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return 'Rejoindre \'$roomName\' ?';
  }

  @override
  String get chatInviteConfirmLabel => 'Accepter';

  @override
  String get chatChooseTextToAddHint =>
      'Selectionnez une partie du message a envoyer au calendrier ou modifiez-la d abord.';

  @override
  String get chatAttachmentAutoDownloadLabel =>
      'Télécharger automatiquement les pièces jointes';

  @override
  String get chatAttachmentAutoDownloadHintOn =>
      'Les pieces jointes de ce chat se telechargeront automatiquement.';

  @override
  String get chatAttachmentAutoDownloadHintOff =>
      'Les pieces jointes sont bloquees jusqu a votre approbation.';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 Fichier : $filename ($size)';
  }

  @override
  String get chatAttachmentFallbackLabel => 'Piece jointe';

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
      'La piece jointe depasse la limite du serveur.';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return 'La piece jointe depasse la limite du serveur ($limit).';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label : \"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => 'Non lus';

  @override
  String get chatEmailEncryptionStatusLabel =>
      'Les e-mails sont chiffrés de bout en bout.';

  @override
  String get messageErrorServiceUnavailableTooltip =>
      'Le service a signale un probleme temporaire.';

  @override
  String get messageErrorServiceUnavailable => 'Service indisponible';

  @override
  String get messageErrorServerNotFound => 'Serveur introuvable';

  @override
  String get messageErrorServerTimeout => 'Delai d attente du serveur';

  @override
  String get messageErrorUnknown => 'Erreur inconnue';

  @override
  String get messageErrorNotEncryptedForDevice =>
      'Non chiffre pour cet appareil';

  @override
  String get messageErrorMalformedKey => 'Cle de chiffrement mal formee';

  @override
  String get messageErrorUnknownSignedPrekey => 'Prekey signee inconnue';

  @override
  String get messageErrorNoDeviceSession => 'Aucune session d appareil';

  @override
  String get messageErrorSkippingTooManyKeys => 'Trop de cles ignorees';

  @override
  String get messageErrorInvalidHmac => 'HMAC invalide';

  @override
  String get messageErrorMalformedCiphertext => 'Chiffre mal forme';

  @override
  String get messageErrorNoKeyMaterial => 'Materiel de cle manquant';

  @override
  String get messageErrorNoDecryptionKey => 'Cle de dechiffrement manquante';

  @override
  String get messageErrorInvalidKex => 'Echange de cles invalide';

  @override
  String get messageErrorUnknownOmemo => 'Erreur OMEMO inconnue';

  @override
  String get messageErrorInvalidAffixElements => 'Elements d affixe invalides';

  @override
  String get messageErrorEmptyDeviceList => 'Liste d appareils vide';

  @override
  String get messageErrorOmemoUnsupported => 'OMEMO non pris en charge';

  @override
  String get messageErrorEncryptionFailure => 'Echec du chiffrement';

  @override
  String get messageErrorInvalidEnvelope => 'Enveloppe invalide';

  @override
  String get messageErrorFileDownloadFailure =>
      'Echec du telechargement du fichier';

  @override
  String get messageErrorFileUploadFailure =>
      'Echec du televersement du fichier';

  @override
  String get messageErrorFileDecryptionFailure =>
      'Echec du dechiffrement du fichier';

  @override
  String get messageErrorFileEncryptionFailure =>
      'Echec du chiffrement du fichier';

  @override
  String get messageErrorPlaintextFileInOmemo =>
      'Fichier en clair dans un message OMEMO';

  @override
  String get chatEmailDeliveryFailed => 'Échec de l’e-mail';

  @override
  String get chatXmppDeliveryFailed => 'Échec de XMPP';

  @override
  String get chatDeliveryKnownXmpp =>
      'Ce contact utilise XMPP. Essaie de lui envoyer le message par XMPP.';

  @override
  String get chatDeliveryTryXmpp =>
      'Si ce contact utilise XMPP, essaie de lui envoyer le message par XMPP.';

  @override
  String get chatDeliveryKnownEmail =>
      'Ce contact utilise l’e-mail. Essaie de lui envoyer un e-mail.';

  @override
  String get chatDeliveryTryEmail =>
      'Si ce contact reçoit des e-mails à cette adresse, essaie de lui en envoyer un.';

  @override
  String get messageErrorEmailSendFailure => 'Echec de l envoi de l email';

  @override
  String get messageErrorEmailAttachmentTooLarge =>
      'Piece jointe email trop volumineuse';

  @override
  String get messageErrorEmailRecipientRejected => 'Destinataire email refuse';

  @override
  String get messageErrorEmailAuthenticationFailed =>
      'Echec de l authentification email';

  @override
  String get messageErrorEmailBounced => 'Email rebondi';

  @override
  String get messageErrorEmailThrottled => 'Email limite';

  @override
  String get messageErrorNotDelivered => 'Non livre';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat n’a pas pu publier les clés de chiffrement de cet appareil. Reconnectez-vous et réessayez.';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      'Aucun appareil de chiffrement utilisable n’est publié pour ce destinataire. Il devra peut-être ouvrir un client compatible OMEMO.';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      'Les clés de chiffrement du destinataire n’ont pas pu être récupérées. Réessayez dans un instant.';

  @override
  String get messageErrorOmemoUntrustedDevice =>
      'Le destinataire possède un appareil de chiffrement non approuvé.';

  @override
  String get messageErrorOmemoCompromisedDevice =>
      'Le destinataire possède un appareil marqué comme compromis.';

  @override
  String get chatEmailResendFailedDetails => 'Impossible de renvoyer l email.';

  @override
  String get authEnableXmppOrSmtp => 'Activez XMPP ou SMTP pour continuer.';

  @override
  String get authUsernamePasswordMismatch =>
      'Saisissez votre nom d’utilisateur et votre mot de passe.';

  @override
  String get authStoredCredentialsOutdated =>
      'Les identifiants enregistrés sont obsolètes. Veuillez vous connecter manuellement.';

  @override
  String get authMissingDatabaseSecrets =>
      'Les secrets de la base locale manquent pour ce compte. Axichat ne peut pas ouvrir vos chats existants. Restaurez l’installation d’origine ou réinitialisez les données locales pour continuer.';

  @override
  String get authInvalidCredentials =>
      'Nom d’utilisateur ou mot de passe incorrect';

  @override
  String get authGenericError => 'Erreur. Veuillez réessayer plus tard.';

  @override
  String get authConnectionUnavailable =>
      'Connexion impossible. Vérifiez votre connexion Internet et réessayez.';

  @override
  String get authStorageLocked =>
      'Le stockage est verrouillé par une autre instance d’Axichat. Fermez les autres fenêtres ou processus et réessayez.';

  @override
  String get authCredentialStorageUnavailable =>
      'Le stockage sécurisé des identifiants est indisponible. Relancez Axichat pour réessayer.';

  @override
  String get authLoginCredentialsStorageFailed =>
      'Cet appareil n’a pas pu stocker les identifiants de connexion. La prochaine fois que vous ouvrirez l’application, vous devrez peut-être vous reconnecter.';

  @override
  String get authEmailServerUnreachable =>
      'Impossible d’atteindre le serveur e-mail. Veuillez réessayer.';

  @override
  String get authEmailSetupFailed =>
      'Échec de la configuration e-mail. Veuillez réessayer.';

  @override
  String get authEmailPasswordMissing =>
      'Mot de passe e-mail enregistré manquant. Veuillez vous connecter manuellement.';

  @override
  String get authEmailAuthFailed =>
      'Échec de l’authentification e-mail. Veuillez vous reconnecter.';

  @override
  String get signupContactAdmin =>
      'Une erreur s’est produite lors de l’inscription. Veuillez contacter l’administrateur de votre serveur.';

  @override
  String get signupFailedTryAgain =>
      'Échec de l’inscription, réessayez plus tard.';

  @override
  String get authPasswordMismatch =>
      'Les nouveaux mots de passe ne correspondent pas.';

  @override
  String get authPasswordChangeEmailNotReady =>
      'Connectez votre messagerie avant de changer votre mot de passe.';

  @override
  String get authPasswordChangeDisabled =>
      'Les changements de mot de passe sont désactivés pour ce compte.';

  @override
  String get authPasswordChangeRejected =>
      'Le mot de passe actuel est incorrect, ou le nouveau mot de passe ne respecte pas les exigences du serveur.';

  @override
  String get authPasswordChangeFailed =>
      'Impossible de changer le mot de passe. Veuillez réessayer plus tard.';

  @override
  String get authPasswordChangeSuccess => 'Mot de passe modifié avec succès.';

  @override
  String get authPasswordChangeReconnectPending =>
      'Mot de passe modifié. L’e-mail se reconnecte en arrière-plan.';

  @override
  String get authPasswordIncorrect =>
      'Mot de passe incorrect. Veuillez réessayer.';

  @override
  String get authDeviceOnlyPasswordUnavailable =>
      'Le mot de passe géré par l’appareil n’est pas disponible sur cet appareil. La récupération du compte est impossible.';

  @override
  String get authAccountNotFound => 'Compte introuvable.';

  @override
  String get authAccountAlreadyExists => 'Le compte existe déjà.';

  @override
  String get authAccountDeletionDisabled =>
      'La suppression du compte est désactivée pour ce compte.';

  @override
  String get authSelfHostedAccountDeletionNotice =>
      'Pour supprimer ce compte auto-hébergé, contactez l’administrateur de votre serveur.';

  @override
  String get authAccountDeletionFailed =>
      'Impossible de supprimer le compte. Veuillez réessayer plus tard.';

  @override
  String get authDemoModeFailed =>
      'Impossible de démarrer le mode démo. Veuillez réessayer.';

  @override
  String authLoginBackoff(Object seconds) {
    return 'Trop de tentatives. Attendez $seconds secondes avant de réessayer.';
  }

  @override
  String get signupAvatarCropTitle => 'Rogner et cadrer';

  @override
  String get signupAvatarCropHint =>
      'Seule la zone à l’intérieur du cercle apparaîtra dans l’avatar final.';

  @override
  String get xmppOperationPubSubBookmarksStart =>
      'Synchronisation des marque-pages...';

  @override
  String get xmppOperationPubSubBookmarksSuccess => 'Marque-pages synchronisés';

  @override
  String get xmppOperationPubSubBookmarksFailure =>
      'Échec de la synchronisation des marque-pages';

  @override
  String get xmppOperationPubSubConversationsStart =>
      'Synchronisation de la liste des chats...';

  @override
  String get xmppOperationPubSubConversationsSuccess =>
      'Liste des chats synchronisée';

  @override
  String get xmppOperationPubSubConversationsFailure =>
      'Échec de la synchronisation de la liste des chats';

  @override
  String get xmppOperationPubSubDraftsStart =>
      'Synchronisation des brouillons...';

  @override
  String get xmppOperationPubSubDraftsSuccess => 'Brouillons synchronisés';

  @override
  String get xmppOperationPubSubDraftsFailure =>
      'Échec de la synchronisation des brouillons';

  @override
  String get xmppOperationDraftSaveStart => 'Enregistrement du brouillon...';

  @override
  String get xmppOperationDraftSaveSuccess => 'Brouillon enregistré';

  @override
  String get xmppOperationDraftSaveFailure =>
      'Échec de l’enregistrement du brouillon';

  @override
  String get xmppOperationPubSubSpamStart =>
      'Synchronisation de la liste de spam...';

  @override
  String get xmppOperationPubSubSpamSuccess => 'Liste de spam synchronisée';

  @override
  String get xmppOperationPubSubSpamFailure =>
      'Échec de la synchronisation de la liste de spam';

  @override
  String get xmppOperationPubSubEmailBlocklistStart =>
      'Synchronisation de la liste de blocage des e-mails...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess =>
      'Liste de blocage des e-mails synchronisée';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure =>
      'Échec de la synchronisation de la liste de blocage des e-mails';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart =>
      'Synchronisation du calendrier...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess =>
      'Calendrier synchronisé';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure =>
      'Échec de la synchronisation du calendrier';

  @override
  String get xmppOperationPubSubAvatarMetadataStart =>
      'Synchronisation des détails de l’avatar...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess =>
      'Détails de l’avatar synchronisés';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure =>
      'Échec de la synchronisation des détails de l’avatar';

  @override
  String get xmppOperationPubSubFetchStart =>
      'Synchronisation des mises à jour du compte...';

  @override
  String get xmppOperationPubSubFetchSuccess =>
      'Mises à jour du compte synchronisées';

  @override
  String get xmppOperationPubSubFetchFailure =>
      'Échec de la synchronisation des mises à jour du compte';

  @override
  String get xmppOperationMamLoginStart => 'Synchronisation des messages...';

  @override
  String get xmppOperationMamLoginSuccess => 'Messages synchronisés';

  @override
  String get xmppOperationMamLoginFailure =>
      'Échec de la synchronisation des messages';

  @override
  String get xmppOperationMamGlobalStart =>
      'Synchronisation de l’historique complet...';

  @override
  String get xmppOperationMamGlobalSuccess => 'Historique synchronisé';

  @override
  String get xmppOperationMamGlobalFailure =>
      'Échec de la synchronisation de l’historique';

  @override
  String get xmppOperationMamMucStart =>
      'Synchronisation de l’historique du salon...';

  @override
  String get xmppOperationMamMucSuccess => 'Historique du salon synchronisé';

  @override
  String get xmppOperationMamMucFailure =>
      'Échec de la synchronisation de l’historique du salon';

  @override
  String get xmppOperationMamFetchStart =>
      'Récupération des messages archivés...';

  @override
  String get xmppOperationMamFetchSuccess => 'Archive récupérée';

  @override
  String get xmppOperationMamFetchFailure =>
      'Échec de la récupération de l’archive';

  @override
  String get xmppOperationMucCreateStart => 'Création du salon...';

  @override
  String get xmppOperationMucCreateSuccess => 'Salon créé';

  @override
  String get xmppOperationMucCreateFailure => 'Échec de la création du salon';

  @override
  String get xmppOperationMucJoinStart => 'Connexion au salon...';

  @override
  String get xmppOperationMucJoinSuccess => 'Salon rejoint';

  @override
  String get xmppOperationMucJoinFailure => 'Échec de la connexion au salon';

  @override
  String get xmppOperationMucAvatarUpdateStart =>
      'Mise à jour de l’avatar du salon...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess =>
      'Avatar du salon mis à jour';

  @override
  String get xmppOperationMucAvatarUpdateFailure =>
      'Échec de la mise à jour de l’avatar du salon';

  @override
  String get xmppOperationSelfAvatarPublishStart =>
      'Publication de l’avatar...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => 'Avatar publié';

  @override
  String get xmppOperationSelfAvatarPublishFailure =>
      'Échec de la publication de l’avatar';

  @override
  String get xmppOperationOmemoInitializationStart =>
      'Préparation du chiffrement...';

  @override
  String get xmppOperationOmemoInitializationSuccess => 'Chiffrement prêt';

  @override
  String get xmppOperationOmemoInitializationFailure =>
      'Échec de la configuration du chiffrement';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart =>
      'Mise à jour de l’appareil de chiffrement...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess =>
      'Appareil de chiffrement mis à jour';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure =>
      'Échec de la mise à jour de l’appareil de chiffrement';

  @override
  String get xmppOperationOmemoDeviceRefreshStart =>
      'Actualisation des appareils de chiffrement...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess =>
      'Appareils de chiffrement actualisés';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure =>
      'Échec de l’actualisation des appareils de chiffrement';

  @override
  String get xmppOperationOmemoSessionStart =>
      'Préparation de la session sécurisée...';

  @override
  String get xmppOperationOmemoSessionSuccess => 'Session sécurisée prête';

  @override
  String get xmppOperationOmemoSessionFailure =>
      'Échec de la configuration de la session sécurisée';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label ($succeeded/$total)';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart =>
      'Rotation des préclés de chiffrement...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess =>
      'Préclés de chiffrement renouvelées';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure =>
      'Échec de la rotation des préclés de chiffrement';

  @override
  String get chatCapabilityReadReceipts => 'Accusés de lecture';

  @override
  String get chatCapabilityTypingIndicators => 'Indicateurs de saisie';

  @override
  String get chatCapabilityMessageHistory => 'Historique des messages';

  @override
  String get chatCapabilityGroupChat => 'Discussion de groupe';

  @override
  String get chatSettingsCapabilitiesTitle => 'Capacités';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return 'Dernière vérification : $timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => 'Aucune fonctionnalité signalée';

  @override
  String get commonChange => 'Modifier';

  @override
  String get commonRefresh => 'Actualiser';

  @override
  String get authForgotUsernameOrPassword =>
      'Nom d’utilisateur ou mot de passe oublié ?';

  @override
  String get authAccountRepairRequired =>
      'Une réparation du compte est nécessaire. Contactez le support ou l’administrateur de votre serveur.';

  @override
  String get authIdempotencyConflict =>
      'Cette demande ne correspond plus à la tentative précédente. Vérifiez le formulaire et réessayez.';

  @override
  String get authRateLimited => 'Trop de tentatives. Réessayez plus tard.';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat reste sous les radars, donc les comptes axi.im ne peuvent pas être créés dans l’app.';

  @override
  String get recoveryTitle => 'Récupération de compte';

  @override
  String get recoverySettingsTitle => 'Récupération de compte';

  @override
  String get recoverySettingsDescription =>
      'Vérifiez ou modifiez les méthodes de récupération de ce compte axi.im.';

  @override
  String get recoverySettingsPasswordDescription =>
      'Saisissez votre mot de passe pour gérer la récupération du compte.';

  @override
  String get recoveryWelcomeTitle => 'Configurer la récupération de compte';

  @override
  String get recoveryWelcomeDescription =>
      'Ajoutez une adresse e-mail de récupération ou une application d’authentification pour les réinitialisations de mot de passe.';

  @override
  String get recoveryAddEmailAction => 'Ajouter un e-mail de récupération';

  @override
  String get recoveryAddTotpAction => 'Ajouter une app d’authentification';

  @override
  String get recoverySkipForNow => 'Ignorer pour l’instant';

  @override
  String get recoveryChooseMethod => 'Choisir une méthode de récupération';

  @override
  String get recoveryEmailCodeAction => 'Code par e-mail';

  @override
  String get recoveryAuthenticatorCodeAction => 'Code d’authentification';

  @override
  String get recoveryUsernamePlaceholder =>
      'Nom d’utilisateur ou adresse axi.im';

  @override
  String get recoveryAxiAccountRequired => 'Saisissez un compte axi.im.';

  @override
  String get recoveryEmailPlaceholder => 'E-mail de récupération';

  @override
  String get recoveryEmailRequired => 'Saisissez un e-mail de récupération.';

  @override
  String recoveryCodeLabel(int length) {
    return 'Code à $length chiffres';
  }

  @override
  String get recoveryCodeRequired => 'Saisissez le code.';

  @override
  String get recoveryCodeIncomplete => 'Saisissez le code à 6 chiffres.';

  @override
  String get recoveryNeutralEmailSent =>
      'Si le compte et l’adresse e-mail de récupération correspondent, un code a été envoyé. Vérifiez votre boîte de réception et vos courriers indésirables.';

  @override
  String get recoveryAuthenticatorCodeHint =>
      'Saisissez le code de votre application d’authentification.';

  @override
  String get recoveryNewPasswordHint =>
      'Choisissez un nouveau mot de passe pour ce compte.';

  @override
  String get recoveryPasswordResetComplete =>
      'Mot de passe réinitialisé. Vous pouvez vous connecter avec le nouveau mot de passe.';

  @override
  String get recoveryRestartRequired =>
      'Relancez la récupération de compte et réessayez.';

  @override
  String get recoveryInvalidCode => 'Le code n’est pas valide.';

  @override
  String get recoveryChallengeExpired =>
      'Ce code a expiré. Relancez cette étape.';

  @override
  String get recoveryChallengeFailed =>
      'Trop de codes incorrects. Relancez cette étape.';

  @override
  String get recoveryNotConfigured =>
      'La récupération de compte n’est pas configurée pour ce compte.';

  @override
  String get recoveryGenericError =>
      'La récupération de compte a échoué. Réessayez.';

  @override
  String get recoveryEmailTitle => 'E-mail de récupération';

  @override
  String get recoveryTotpTitle => 'App d’authentification';

  @override
  String get recoveryEnabled => 'Activé';

  @override
  String get recoveryNotSet => 'Non configuré';

  @override
  String get recoveryEmailSetupCodeHint =>
      'Saisissez le code envoyé à votre adresse e-mail de récupération. Si vous ne le voyez pas, vérifiez vos courriers indésirables.';

  @override
  String get recoveryTotpSetupHint =>
      'Ajoutez ce secret à votre application d’authentification, puis saisissez le code à 6 chiffres.';

  @override
  String get recoveryTotpSetupStartHint =>
      'Générez un secret d’authentification pour ce compte, puis saisissez le code à 6 chiffres de votre app.';

  @override
  String get recoveryCreateNewTotpAction => 'Créer';

  @override
  String get recoveryRemoveEmailTitle => 'Supprimer l’e-mail de récupération';

  @override
  String get recoveryRemoveTotpTitle => 'Supprimer l’app d’authentification';

  @override
  String get recoveryRemoveConfirmMessage =>
      'Supprimer cette méthode de récupération ?';

  @override
  String get calendarSyncedReminderNoticeTitle =>
      'Alertes de rappel désactivées';

  @override
  String get calendarSyncedReminderNoticeMessage =>
      'Autorisez les notifications pour recevoir des rappels.';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      'Autorisez « Alarmes et rappels » pour recevoir des alertes quand Axichat est fermée.';

  @override
  String get calendarSyncedReminderEnableAction => 'Activer';

  @override
  String get calendarReminderLimitedTitle => 'Rappels limités';

  @override
  String get calendarReminderCapacityMessage =>
      'Cet appareil ne peut pas programmer tous les rappels. Ouvrez régulièrement Axichat pour en programmer d’autres à mesure que des places se libèrent.';

  @override
  String get calendarReminderAppOnlyMessage =>
      'Laissez Axichat ouvert pour recevoir les rappels sur cet appareil.';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      'Certains rappels sont en attente faute de place. Laissez Axichat ouvert pour recevoir les rappels et programmer les suivants.';

  @override
  String get calendarReminderUnavailableMessage =>
      'Cet appareil n’a pas pu programmer certains rappels. Rouvrez Axichat pour réessayer.';

  @override
  String get calendarReminderBeforeStartLabel => 'Avant le début';

  @override
  String get calendarReminderBeforeDeadlineLabel => 'Avant l\'échéance';

  @override
  String get calendarReminderAtStartLabel => 'Au début';

  @override
  String get calendarReminderAtDeadlineLabel => 'À l\'échéance';

  @override
  String get calendarReminderAdvancedAlarms => 'Alarmes avancées';

  @override
  String get calendarReminderAdvancedAlarmsActive => 'Actif';

  @override
  String get calendarReminderAdvancedAlarmsApplied =>
      'Alarmes avancées appliquées';

  @override
  String get calendarReminderNotificationsRequiredTitle =>
      'Les rappels nécessitent les notifications';

  @override
  String get calendarReminderNotificationsRequiredMessage =>
      'Activez les notifications pour ajouter des rappels sur cet appareil.';

  @override
  String get calendarReminderOpenSettings => 'Ouvrir les réglages';

  @override
  String get calendarReminderMixedLabel => 'Mixte';

  @override
  String get calendarLinkGeoSectionTitle => 'Lien et position';

  @override
  String get calendarLinkHint => 'Lien';

  @override
  String get calendarLatitudeHint => 'Latitude';

  @override
  String get calendarLongitudeHint => 'Longitude';

  @override
  String get calendarAvailabilityCardShareLabel => 'Disponibilité';

  @override
  String get calendarAvailabilityCardShareSubtitle =>
      'Touchez pour voir libre/occupé.';

  @override
  String get calendarAvailabilityViewerSourceLabel => 'Comparer avec';

  @override
  String get calendarAvailabilityViewerPersonalLabel => 'Calendrier personnel';

  @override
  String get calendarAvailabilityViewerChatLabel => 'Calendrier du chat';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return 'Calendrier du chat : $label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint =>
      'Touchez un créneau commun pour le demander.';

  @override
  String get calendarAvailabilityViewerTitleFallback => 'Libre/occupé';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return 'Libre/occupé pour $owner';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return 'Occupé : $owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => 'Commun';

  @override
  String commonDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semaines',
      one: '$count semaine',
    );
    return '$_temp0';
  }

  @override
  String commonDurationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '$count jour',
    );
    return '$_temp0';
  }

  @override
  String get calendarCategoriesSectionTitle => 'Catégories';

  @override
  String get calendarCategoriesHint => 'Ajouter une catégorie';

  @override
  String get calendarAttachmentsTitle => 'Pièces jointes';

  @override
  String get calendarChecklistTitle => 'Liste de contrôle';

  @override
  String get calendarParticipantRoleChair => 'Présidence';

  @override
  String get calendarParticipantRoleRequired => 'Obligatoire';

  @override
  String get calendarParticipantRoleOptional => 'Facultatif';

  @override
  String get calendarParticipantRoleNonParticipant => 'Non-participant';

  @override
  String get calendarParticipantStatusNeedsAction => 'Action requise';

  @override
  String get calendarParticipantStatusAccepted => 'Accepté';

  @override
  String get calendarParticipantStatusDeclined => 'Refusé';

  @override
  String get calendarParticipantStatusTentative => 'Provisoire';

  @override
  String get calendarParticipantStatusDelegated => 'Délégué';

  @override
  String get calendarParticipantStatusCompleted => 'Terminé';

  @override
  String get calendarParticipantStatusInProcess => 'En cours';

  @override
  String get calendarInvitationStatusTitle => 'Statut de l\'invitation';

  @override
  String get calendarInvitationMethodLabel => 'Méthode';

  @override
  String get calendarInvitationSequenceLabel => 'Séquence';

  @override
  String get calendarInvitationRequestStatusLabel => 'Statut de la demande';

  @override
  String get meetingRequestsTitle => 'Invitations à des réunions';

  @override
  String get meetingRequestsEmpty => 'Aucune invitation à une réunion';

  @override
  String get meetingsTitle => 'Réunions';

  @override
  String get meetingsEmpty => 'Aucune réunion pour le moment';

  @override
  String get meetingsNewAction => 'Nouvelle réunion';

  @override
  String get meetingsRequestsTab => 'Demandes';

  @override
  String get meetingsUpcomingTab => 'À venir';

  @override
  String get meetingsHistoryTab => 'Historique';

  @override
  String get meetingsUpcomingEmpty => 'Aucune réunion à venir';

  @override
  String get meetingsHistoryEmpty => 'Aucun historique de réunion';

  @override
  String get meetingBasicsLabel => 'Informations de base';

  @override
  String get meetingGuestsLabel => 'Invités';

  @override
  String get meetingAccountRequired => 'Choisissez un compte e-mail.';

  @override
  String get meetingGuestsRequired => 'Ajoutez au moins un invité.';

  @override
  String get meetingTimeZoneInvalid => 'Saisissez un fuseau horaire valide.';

  @override
  String get meetingDateRangeInvalid =>
      'La fin doit être postérieure au début.';

  @override
  String get meetingRemovedRecipientsHelp =>
      'Ces invités recevront une annulation lorsque vous enverrez cette mise à jour.';

  @override
  String get meetingPeopleLabel => 'Personnes';

  @override
  String get meetingGuestRoleRequired =>
      'Dans Rôles des invités, choisissez Obligatoire ou Facultatif pour chaque invité.';

  @override
  String get meetingGuestRolesLabel => 'Rôles des invités';

  @override
  String get meetingGuestAddressHint =>
      'Ajouter n’importe quelle adresse e-mail';

  @override
  String get meetingRequestResponsesLabel => 'Demander une réponse aux invités';

  @override
  String get meetingTitleHint => 'Titre de la réunion';

  @override
  String get meetingUntitledTitle => 'Réunion sans titre';

  @override
  String get meetingAccountUnavailable =>
      'Le compte e-mail de cette réunion n’est pas disponible.';

  @override
  String get meetingAllDayLabel => 'Toute la journée';

  @override
  String get calendarTimeZoneSetting => 'Fuseau horaire du calendrier';

  @override
  String get calendarUseDeviceTimeZone =>
      'Utiliser le fuseau horaire de l’appareil';

  @override
  String get calendarTimeZoneInvalidSlot =>
      'Cette heure n’existe pas dans le fuseau horaire sélectionné.';

  @override
  String get meetingTimeZoneLabel => 'Fuseau horaire';

  @override
  String get meetingTimeZoneSearchHint =>
      'Rechercher une ville ou un fuseau horaire';

  @override
  String get meetingLocationMissing => 'Aucun lieu renseigné';

  @override
  String get meetingOpenLink => 'Ouvrir le lien de la réunion';

  @override
  String get meetingLocationFieldLabel => 'Lieu';

  @override
  String get meetingUrlFieldLabel => 'Lien de la réunion';

  @override
  String get meetingDescriptionFieldLabel => 'Description';

  @override
  String get meetingTypeTask => 'Tâche';

  @override
  String get meetingTypeMeeting => 'Réunion';

  @override
  String get meetingConvertAction =>
      'Créer une réunion à partir de cet élément';

  @override
  String get meetingScheduleAgain => 'Planifier à nouveau';

  @override
  String get meetingScheduleAgainInvalid =>
      'Cette heure est indisponible à cette date. Choisissez une autre date.';

  @override
  String get meetingEditAction => 'Modifier la réunion';

  @override
  String get meetingRelayWarning =>
      'L’e-mail a été relayé par un autre expéditeur. L’identité de la réponse provient de la réponse du calendrier.';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return 'Les actions de réunion pour $mailbox ne sont pas disponibles sur cet appareil.';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address a accepté';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address participera peut-être';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address a refusé';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return 'Organisateur : $address';
  }

  @override
  String meetingLocationLabel(String location) {
    return 'Lieu : $location';
  }

  @override
  String get meetingAcceptAction => 'Accepter';

  @override
  String get meetingRespondAction => 'Envoyer la réponse';

  @override
  String get meetingTentativeAction => 'Provisoire';

  @override
  String get meetingDeclineAction => 'Refuser';

  @override
  String get meetingStatusDraft => 'Brouillon';

  @override
  String get meetingStatusScheduled => 'Planifiée';

  @override
  String get meetingStatusPast => 'Passée';

  @override
  String get meetingStatusNeedsAction => 'Réponse requise';

  @override
  String get meetingStatusAccepted => 'Acceptée';

  @override
  String get meetingStatusTentative => 'Provisoire';

  @override
  String get meetingStatusDeclined => 'Refusée';

  @override
  String get meetingStatusCancelled => 'Annulée';

  @override
  String get meetingStatusInvalid => 'Invitation non valide';

  @override
  String meetingResponseSubject(String title) {
    return 'Re : $title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return 'Acceptée : $title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return 'Acceptée provisoirement : $title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return 'Refusée : $title';
  }

  @override
  String get meetingSendFailed =>
      'Certains e-mails de réunion n’ont pas pu être envoyés. Vérifiez les destinataires et réessayez.';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return 'L’objet de l’e-mail de réunion ne doit pas dépasser $max $unit. Raccourcissez le titre de la réunion et réessayez.';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return 'L’invitation à la réunion est trop volumineuse (maximum $max $unit). Raccourcissez les détails et réessayez.';
  }

  @override
  String get meetingInvitationUnsupported =>
      'Cette invitation ne peut pas être traitée en toute sécurité.';

  @override
  String get meetingUnavailable => 'Cette réunion n’est plus disponible.';

  @override
  String get meetingViewOriginalEmail => 'Voir l’e-mail d’origine';

  @override
  String get meetingOriginalEmailTitle => 'E-mail d’origine';

  @override
  String get meetingViewInChat => 'Voir dans la discussion';

  @override
  String get meetingSourceUnavailable =>
      'Le message d’origine de la réunion n’est pas disponible.';

  @override
  String get meetingEmailAwaitingSend =>
      'En attente de confirmation de l’envoi de l’e-mail.';

  @override
  String get meetingInvitationsUseEmail =>
      'Les invitations sont envoyées par e-mail.';

  @override
  String get meetingSendInvitationAction => 'Envoyer l’invitation';

  @override
  String meetingRequestSubject(String title) {
    return 'Invitation : $title';
  }

  @override
  String get meetingRequestComposerSubtitle =>
      'Envoyer une demande de réunion par e-mail.';

  @override
  String get meetingEmailActionSubtitle =>
      'Des e-mails d’annulation seront envoyés aux invités sélectionnés.';

  @override
  String get meetingEmailMessageLabel => 'Message de l’e-mail';

  @override
  String get meetingRemovedRecipientsLabel => 'Participants supprimés';

  @override
  String get meetingRequestSent => 'E-mail de réunion transmis pour envoi.';

  @override
  String get meetingDetailsTitle => 'Détails de la réunion';

  @override
  String meetingAttendeesLabel(String addresses) {
    return 'Participants : $addresses';
  }

  @override
  String get meetingSendUpdateAction => 'Envoyer la mise à jour';

  @override
  String get meetingCancelAction => 'Annuler la réunion';

  @override
  String meetingUpdateSubject(String title) {
    return 'Mise à jour : $title';
  }

  @override
  String meetingUpdateBody(String title) {
    return 'Réunion mise à jour : $title';
  }

  @override
  String get meetingRescheduleTitle => 'Replanifier la réunion ?';

  @override
  String meetingRescheduleMessage(String title) {
    return 'Cela mettra à jour $title et enverra un e-mail à chaque invité affiché ci-dessous.';
  }

  @override
  String get meetingRescheduleCurrentTime => 'Horaire actuel';

  @override
  String get meetingRescheduleNewTime => 'Nouvel horaire';

  @override
  String get meetingRescheduleAction => 'Replanifier';

  @override
  String meetingCancelSubject(String title) {
    return 'Annulée : $title';
  }

  @override
  String meetingCancelBody(String title) {
    return 'Réunion annulée : $title';
  }

  @override
  String get meetingScheduleRequired =>
      'Planifiez l’élément avant d’envoyer une invitation à une réunion.';

  @override
  String get calendarMethodPublish => 'Publier';

  @override
  String get calendarMethodRequest => 'Demander';

  @override
  String get calendarMethodReply => 'Répondre';

  @override
  String get calendarMethodCancel => 'Annuler';

  @override
  String get calendarMethodAdd => 'Ajouter';

  @override
  String get calendarMethodRefresh => 'Actualiser';

  @override
  String get calendarMethodCounter => 'Contre-proposition';

  @override
  String get calendarMethodDeclineCounter => 'Refuser la contre-proposition';

  @override
  String get calendarIcsDiagnosticsTitle => 'Diagnostic ICS';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => 'Métadonnées';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle => 'Propriétés brutes';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle => 'Composants bruts';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => 'Non défini';

  @override
  String get calendarIcsDiagnosticsParametersLabel => 'Paramètres';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => 'Propriétés';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => 'Sous-composants';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => 'Propriété';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => 'Composant';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => 'Paramètre';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count propriétés',
      one: '$count propriété',
    );
    return '$_temp0';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sous-composants',
      one: '$count sous-composant',
    );
    return '$_temp0';
  }

  @override
  String get calendarRecurrenceFrequencyNever => 'Jamais';

  @override
  String get calendarRecurrenceFrequencyDaily => 'Quotidien';

  @override
  String get calendarRecurrenceFrequencyWeekdays => 'Jours ouvrés';

  @override
  String get calendarRecurrenceFrequencyWeekly => 'Hebdomadaire';

  @override
  String get calendarRecurrenceFrequencyMonthly => 'Mensuel';

  @override
  String get calendarRecurrenceFrequencyYearly => 'Annuel';

  @override
  String get calendarRecurrenceIntervalDays => 'jour(s)';

  @override
  String get calendarRecurrenceIntervalWeeks => 'semaine(s)';

  @override
  String get calendarRecurrenceIntervalMonths => 'mois';

  @override
  String get calendarRecurrenceIntervalYears => 'année(s)';

  @override
  String get calendarRecurrenceIntervalTimes => 'fois';

  @override
  String get calendarRecurrenceRepeatEveryLabel => 'Répéter tous les';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => 'Règles avancées';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel =>
      'Règles avancées appliquées';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => 'Actif';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => 'Règles de jour';

  @override
  String get calendarRecurrenceWeekdayRulesHelper =>
      'Ajoutez des règles comme chaque lundi ou 1er vendredi.';

  @override
  String get calendarRecurrenceMonthsLabel => 'Mois';

  @override
  String get calendarRecurrenceMonthDaysLabel => 'Jours du mois';

  @override
  String get calendarRecurrenceMonthDaysHint => 'p. ex. 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => 'Jours de l\'année';

  @override
  String get calendarRecurrenceYearDaysHint => 'p. ex. 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => 'Numéros de semaine';

  @override
  String get calendarRecurrenceWeekNumbersHint => 'p. ex. 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => 'Positions';

  @override
  String get calendarRecurrenceSetPositionsHint => 'p. ex. 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => 'Dates supplémentaires';

  @override
  String get calendarRecurrenceAdditionalDatesHint =>
      'Choisir une date à ajouter';

  @override
  String get calendarRecurrenceExcludedDatesLabel => 'Dates exclues';

  @override
  String get calendarRecurrenceExcludedDatesHint =>
      'Choisir une date à exclure';

  @override
  String get calendarRecurrenceTimeFiltersLabel => 'Filtres horaires';

  @override
  String get calendarRecurrenceHoursLabel => 'Heures';

  @override
  String get calendarRecurrenceMinutesLabel => 'Minutes';

  @override
  String get calendarRecurrenceSecondsLabel => 'Secondes';

  @override
  String get calendarRecurrenceEndHeaderLabel => 'Fin';

  @override
  String get calendarRecurrenceEndModeNever => 'Jamais';

  @override
  String get calendarRecurrenceEndModeUntil => 'À la date';

  @override
  String get calendarRecurrenceEndModeCount => 'Après N occurrences';

  @override
  String get calendarRecurrenceOccurrences => 'occurrences';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '≈ $count occurrences';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return 'Se termine le $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => 'Chaque';

  @override
  String get calendarRecurrenceOrdinalFirst => '1er';

  @override
  String get calendarRecurrenceOrdinalSecond => '2e';

  @override
  String get calendarRecurrenceOrdinalThird => '3e';

  @override
  String get calendarRecurrenceOrdinalFourth => '4e';

  @override
  String get calendarRecurrenceOrdinalFifth => '5e';

  @override
  String get calendarRecurrenceOrdinalLast => 'Dernier';

  @override
  String get calendarRecurrenceOrdinalSecondLast => 'Avant-dernier';

  @override
  String get calendarRecurrenceOrdinalThirdLast => '3e depuis la fin';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '4e depuis la fin';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '5e depuis la fin';

  @override
  String get serviceAdvisoryIncidentTitle => 'Incident du service axi.im';

  @override
  String get serviceAdvisoryMaintenanceTitle =>
      'Maintenance planifiée d’axi.im';

  @override
  String get serviceAdvisoryIncidentLabel => 'Incident de service';

  @override
  String get serviceAdvisoryMaintenanceLabel => 'Maintenance planifiée';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return 'Prévue pour $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return 'Active jusqu’à $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return 'Active depuis $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return 'Mis à jour $time';
  }

  @override
  String get serviceAdvisoryViewStatus => 'Voir l’état';

  @override
  String get serviceAdvisoryDismiss => 'Masquer l’avis d’état';

  @override
  String get linkedXmppAccountsTitle => 'Comptes XMPP liés';

  @override
  String get linkedXmppAccountsDescription =>
      'Envoyez et recevez des messages directs depuis vos autres comptes XMPP.';

  @override
  String get linkedXmppAccountsReplyNotice =>
      'Choisir un autre compte ouvre sa discussion distincte avec ce contact. Cette discussion conserve son compte d’origine et son historique.';

  @override
  String get linkedXmppAccountsDeviceNotice =>
      'Connectez chaque compte séparément sur chaque appareil utilisé.';

  @override
  String get linkedXmppLoadOlderConversations =>
      'Charger les conversations précédentes';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      'Inclut les anciens messages directs envoyés et reçus. Les pièces jointes ne sont pas téléchargées.';

  @override
  String get linkedXmppOlderConversationsExhausted =>
      'Tout l’historique lié disponible est chargé.';

  @override
  String get linkedXmppAccountsEmpty => 'Aucun compte XMPP lié.';

  @override
  String get linkedXmppAddAccount => 'Lier un compte XMPP';

  @override
  String get linkedXmppEditAccount => 'Paramètres du compte lié';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint =>
      'Mot de passe (laissez vide pour conserver l’actuel)';

  @override
  String get linkedXmppRememberPasswordLabel =>
      'Mémoriser ce mot de passe sur cet appareil';

  @override
  String get linkedXmppRememberPasswordDescription =>
      'Si cette option est désactivée, saisissez à nouveau le mot de passe après vous être déconnecté ou avoir redémarré Axichat.';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      'Votre compte principal n’est pas mémorisé. Ce mot de passe est donc conservé uniquement jusqu’à votre déconnexion ou au redémarrage d’Axichat.';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat n’a pas pu accéder, enregistrer ou supprimer en toute sécurité un mot de passe XMPP lié. Vérifiez le stockage sécurisé de cet appareil avant de continuer.';

  @override
  String get linkedXmppAdvancedOptions => 'Options avancées du serveur';

  @override
  String get linkedXmppHostPlaceholder => 'Hôte XMPP (facultatif)';

  @override
  String get linkedXmppEndpointSecurityLabel => 'Sécurité de la connexion';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => 'TLS direct';

  @override
  String get linkedXmppDiscoveryDescription =>
      'Laissez les champs du serveur vides pour utiliser les paramètres DNS du domaine du compte.';

  @override
  String get mucRoomBookmarkPending =>
      'Salon favori en attente de synchronisation';

  @override
  String get draftSyncProtectedContent =>
      'Conservé sur cet appareil pour protéger la conversation';

  @override
  String get contactsSortAlphabetical => 'Ordre alphabétique';

  @override
  String get contactsSortRecentlyAdded => 'Ajoutés récemment';

  @override
  String get contactsSortRecentlyMessaged => 'Messages récents';

  @override
  String get contactsSaveDestination => 'Enregistrer dans';

  @override
  String get rosterRejectionUnconfirmed =>
      'Impossible de confirmer le refus. Réessayez.';

  @override
  String get contactsChooseRoster => 'Choisir une liste de contacts';

  @override
  String get contactsRoomNotAllowed =>
      'Les discussions de groupe ne peuvent pas être ajoutées comme contacts.';

  @override
  String contactsRosterNameMismatch(String name) {
    return 'Le serveur a enregistré le nom « $name ». Continuez pour conserver ce nom et demander le statut de connexion.';
  }

  @override
  String get contactsRosterNameMissing =>
      'Le serveur a enregistré le contact sans nom. Continuez pour demander son statut de connexion.';

  @override
  String get contactsRosterAddIncomplete =>
      'Contact enregistré. Réessayez de demander son statut de connexion.';

  @override
  String contactsAlreadyInRoster(String account) {
    return 'Ce contact figure déjà dans la liste XMPP de $account.';
  }

  @override
  String get linkedXmppEnableAccount => 'Activer';

  @override
  String get linkedXmppDisableAccount => 'Désactiver le compte';

  @override
  String get linkedXmppStatusDisabled => 'Désactivé';

  @override
  String get linkedXmppStatusPaused => 'En pause en arrière-plan';

  @override
  String get linkedXmppStatusNeedsPassword => 'Mot de passe requis';

  @override
  String get linkedXmppStatusEncryptionUnavailable =>
      'Connecté ; OMEMO indisponible';

  @override
  String get linkedAccountCheckInternet =>
      'Vérifiez votre connexion Internet et réessayez.';

  @override
  String get linkedAccountReconnectPassword =>
      'Saisissez votre mot de passe pour vous reconnecter.';

  @override
  String get linkedXmppStatusConnectionFailed => 'Échec de la connexion';

  @override
  String get linkedXmppMamUnsupportedError =>
      'L’importation des archives est indisponible, car le serveur de ce compte ne prend pas en charge les archives de messages XMPP (XEP-0313).';

  @override
  String get linkedXmppRemoveTitle => 'Supprimer le compte lié ?';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat cessera de se connecter à $account. Les messages importés resteront dans votre historique.';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      'Le compte a été supprimé d’Axichat, mais son appareil OMEMO n’a pas pu être retiré du serveur externe. Axichat réutilisera cet appareil si vous liez à nouveau le compte et tentera de le retirer la prochaine fois que vous supprimerez le compte.';

  @override
  String get linkedXmppPrincipalAccountError =>
      'Associez un compte autre que votre compte Axichat principal.';

  @override
  String get linkedAxiImAccountError =>
      'Vous ne pouvez pas associer de compte @axi.im.';

  @override
  String get linkedXmppPortError =>
      'Saisissez un port compris entre 1 et 65535.';

  @override
  String get linkedXmppServerFieldsError =>
      'Saisissez à la fois un hôte XMPP et un port, ou laissez les deux champs vides.';

  @override
  String get chatEncryptionTitle => 'Chiffrement des messages';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => 'Texte en clair';

  @override
  String get chatPlaintextConfirmation =>
      'Les nouveaux messages de cette discussion seront envoyés sans chiffrement de bout en bout.';

  @override
  String get chatEncryptionDescription =>
      'OMEMO chiffre le contenu des messages et les fichiers, mais les nouveaux appareils peuvent ne pas déchiffrer les anciens messages archivés. Les réactions et les invitations nécessitent des appareils compatibles. Les serveurs peuvent toujours voir les indicateurs de saisie, les accusés de réception et de lecture, et les métadonnées de routage.';

  @override
  String get chatEncryptionEnableAction => 'Chiffrer les messages';

  @override
  String get chatEncryptionDisableAction => 'Désactiver le chiffrement';

  @override
  String get chatEncryptionLearnMore => 'En savoir plus';

  @override
  String get chatEncryptionShowLess => 'Afficher moins';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      'Ce message a été chiffré pour d’autres appareils. C’est normal pour les anciens messages lorsque vous vous connectez sur un nouvel appareil. Un appareil qui l’a reçu peut encore être en mesure de l’afficher. Réparer ou désactiver le chiffrement ne permet pas de déchiffrer ce message.';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      'Cet appareil ne possède pas la clé nécessaire pour lire ce message. Une réparation ne peut pas recréer cette clé. Un autre appareil qui l’a reçu possède peut-être encore une copie lisible.';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      'Cet appareil ne possède pas la session de chiffrement nécessaire pour lire ce message. Cela peut arriver après une réinstallation ou une réinitialisation du chiffrement. Un autre appareil qui l’a reçu possède peut-être encore une copie lisible.';

  @override
  String get chatEncryptionRepairExplanation =>
      'La session de chiffrement avec l’appareil expéditeur n’a pas pu traiter ce message. La réparation crée une nouvelle session pour les futurs messages ; elle ne garantit pas la récupération de celui-ci. L’expéditeur devra peut-être le renvoyer.';

  @override
  String get chatEncryptionRecipientExplanation =>
      'Aucun appareil de chiffrement compatible n’est disponible pour ce contact. Il doit peut-être ouvrir un client prenant en charge l’ancien OMEMO. Réessayez lorsque ses appareils sont disponibles. Désactiver le chiffrement concerne les futurs envois ; cela ne renvoie pas ce message.';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat n’a pas pu récupérer de clés de chiffrement utilisables pour les appareils de ce contact. Son client ou son serveur est peut-être temporairement indisponible. Réessayez après vous être reconnecté ou lorsque votre contact ouvre son client.';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat n’a pas pu publier les clés de chiffrement de cet appareil sur votre serveur. Vos contacts en ont besoin pour vous envoyer des messages chiffrés. Reconnectez-vous et réessayez.';

  @override
  String get chatComposerEncryptedMessageHint => 'Envoyer un message chiffré';

  @override
  String get chatComposerPlaintextMessageHint => 'Envoyer un message en clair';

  @override
  String chatReceivedThroughLabel(String address) {
    return 'Reçu via $address';
  }

  @override
  String chatSendingFromLabel(String address) {
    return 'Envoi depuis $address';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => 'Reçu via';

  @override
  String get chatMessageDetailsSendingFromLabel => 'Envoyé depuis';

  @override
  String get chatsAllAccounts => 'Tous les comptes';

  @override
  String get chatsFilterAccounts => 'Filtrer par compte';

  @override
  String chatsAccountLabel(String address) {
    return 'Compte : $address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      'Reconnectez cette boîte mail dans Paramètres pour envoyer depuis celle-ci, ou continuez avec votre compte principal.';

  @override
  String get chatExternalMailboxUnavailable =>
      'Cette boîte mail n’est pas disponible sur cet appareil. Vous pouvez continuer avec votre compte principal.';

  @override
  String get chatLinkedContinueFailed =>
      'Impossible d’ouvrir la discussion du compte principal. Votre message a été conservé ici. Réessayez.';

  @override
  String chatLinkedContinueAs(String address) {
    return 'Continuer en tant que $address';
  }

  @override
  String get chatLinkedContinueDescription =>
      'Ouvrir la discussion distincte du compte principal avec ce contact. Cette discussion conserve son compte d’origine et son historique.';

  @override
  String get chatLinkedRelatedHistory => 'Historique des comptes liés';

  @override
  String get chatLinkedViewHistory => 'Voir la conversation';

  @override
  String get chatHistoryImage => 'Image';

  @override
  String get chatHistoryVideo => 'Vidéo';

  @override
  String get chatHistoryFile => 'Fichier';

  @override
  String chatLinkedUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages liés non lus',
      one: '1 message lié non lu',
    );
    return '$_temp0';
  }

  @override
  String get omemoFallbackBody =>
      'Je vous ai envoyé un message chiffré avec OMEMO, mais votre client ne le prend pas en charge.';

  @override
  String get commonWorking => 'En cours';

  @override
  String get composerPendingRecipientRequired =>
      'Ajoutez ou effacez le destinataire en attente avant de continuer.';

  @override
  String get chatsUnreadOnly => 'Non lues uniquement';

  @override
  String get chatsUnreadFilteredEmpty =>
      'Aucune conversation non lue ne correspond à ces filtres';

  @override
  String get focusRegionNavigation => 'Navigation';

  @override
  String get focusRegionList => 'Liste active';

  @override
  String get focusRegionComposer => 'Rédaction du message';

  @override
  String get calendarMonthViewAllEvents => 'Voir tous les événements';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date : $eventCount événements, $meetingCount réunions';
  }

  @override
  String get chatHistoryFirstUnread => 'Premier non lu';

  @override
  String get chatHistoryLatest => 'Le plus récent';

  @override
  String get chatHistoryLoadOlder => 'Charger les anciens messages';

  @override
  String get chatHistoryWrite => 'Écrire un message';

  @override
  String get chatHistoryEnterMessage => 'Lire le message';

  @override
  String get chatHistoryReturnToMessage => 'Revenir au message';

  @override
  String get chatHistoryTargetUnavailable =>
      'Ce message n’est plus disponible.';

  @override
  String contactsRequestsAction(int count) {
    return 'Invitations de contact XMPP ($count)';
  }

  @override
  String get contactsRequestsTitle => 'Invitations de contact XMPP';

  @override
  String get rosterAcceptRequest => 'Accepter';

  @override
  String get rosterRejectRequest => 'Refuser';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return 'Accepter la demande de contact de $jid';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return 'Refuser la demande de contact de $jid';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return 'Tâche : $title, $date, $timeRange, $status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return 'Réunion : $title, $date, $timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return 'Événement sur toute la journée : $title, $date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return 'Réunion sur toute la journée : $title, $date';
  }

  @override
  String get commonPlay => 'Lire';

  @override
  String get commonPause => 'Mettre en pause';

  @override
  String get authShowPassword => 'Afficher le mot de passe';

  @override
  String get authHidePassword => 'Masquer le mot de passe';

  @override
  String get debugDeleteStoredCredentials =>
      'Supprimer les identifiants enregistrés';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return 'Retirer de $name';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab et Maj+Tab parcourent les commandes. F6 et Maj+F6 parcourent les zones de l’application.';

  @override
  String get keyboardHelpCollections =>
      'Utilisez les flèches et Début/Fin dans les listes et menus. Tab quitte la liste. Entrée ou Espace active une action.';

  @override
  String get keyboardHelpReading =>
      'Dans l’historique, Entrée ouvre le contenu d’un message. Échap ou Revenir au message retourne au résumé. Les champs de texte gardent leurs touches de modification habituelles.';

  @override
  String get keyboardHelpSurfaces =>
      'Échap ferme le menu ou dialogue le plus imbriqué et revient à la commande qui l’a ouvert. Retour et Fermer sont aussi disponibles.';

  @override
  String get keyboardHelpRecipients =>
      'Acceptez un destinataire avec Entrée, une suggestion ou Ajouter. Tab n’en ajoute jamais. Confirmez ou effacez le texte de destinataire en attente avant d’envoyer.';

  @override
  String get emailHtmlPreparing => 'Préparation du message…';

  @override
  String get emailHtmlPreparationFailed =>
      'Le message n’a pas pu être préparé. Réessayez.';

  @override
  String get emailHtmlBudgetExceeded =>
      'Ce message est trop volumineux ou complexe pour être affiché entièrement.';

  @override
  String get emailHtmlRowHeader => 'En-tête de ligne';

  @override
  String get recoveryCopySecret => 'Copier le secret d’authentification';

  @override
  String get recoveryCopySetupUri =>
      'Copier le lien de configuration de l’authentificateur';

  @override
  String get avatarCropLeftLabel => 'Position gauche (pixels)';

  @override
  String get avatarCropTopLabel => 'Position supérieure (pixels)';

  @override
  String get avatarCropSideLabel => 'Taille du carré (pixels)';

  @override
  String get avatarCropApply => 'Appliquer le recadrage';

  @override
  String get avatarCropReset => 'Centrer le recadrage';

  @override
  String get avatarCropInvalid =>
      'Saisissez un recadrage carré dans les limites de l’image.';

  @override
  String get attachmentPdfLoading => 'Chargement du document…';

  @override
  String get attachmentPdfOpenFailed => 'Ce document n’a pas pu être ouvert.';

  @override
  String get attachmentPdfPasswordRequired =>
      'Saisissez le mot de passe du document.';

  @override
  String get attachmentPdfPasswordIncorrect =>
      'Le mot de passe n’a pas été accepté. Réessayez.';

  @override
  String get attachmentPdfPasswordLabel => 'Mot de passe du document';

  @override
  String get attachmentPdfUnlock => 'Déverrouiller le document';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return 'Page $page sur $pageCount';
  }

  @override
  String get attachmentPdfPreviousPage => 'Page précédente';

  @override
  String get attachmentPdfNextPage => 'Page suivante';

  @override
  String get attachmentPdfShowText => 'Lire le texte de la page';

  @override
  String get attachmentPdfShowDocument => 'Afficher le document';

  @override
  String get attachmentPdfPageLoading => 'Chargement du texte de la page…';

  @override
  String get attachmentPdfPageFailed =>
      'Le texte de cette page n’a pas pu être lu.';

  @override
  String get attachmentPdfImageOnly =>
      'Cette page ne contient aucun texte extractible. Elle peut contenir une image ou du texte numérisé.';

  @override
  String get attachmentPdfEmpty => 'Ce document ne contient aucune page.';

  @override
  String get attachmentPdfPageLinks => 'Liens de la page';

  @override
  String attachmentPdfGoToPage(int page) {
    return 'Aller à la page $page';
  }

  @override
  String get attachmentPdfTextTruncated =>
      'Seul le début de cette page est affiché.';

  @override
  String get attachmentDownloadVideo => 'Télécharger la vidéo';

  @override
  String get attachmentPlayVideo => 'Lire la vidéo';

  @override
  String get attachmentPauseVideo => 'Mettre la vidéo en pause';

  @override
  String get avatarApplyColor => 'Appliquer la couleur';

  @override
  String get avatarColorCodeLabel => 'Code couleur (AARRGGBB)';

  @override
  String get avatarColorCodeInvalid =>
      'Saisissez 8 chiffres hexadécimaux : alpha, rouge, vert, bleu.';

  @override
  String get avatarColorPresetAccent => 'Accentuation';

  @override
  String get avatarColorPresetPrimary => 'Principale';

  @override
  String get avatarColorPresetSecondary => 'Secondaire';

  @override
  String get avatarColorPresetCard => 'Carte';

  @override
  String get avatarColorPresetBackground => 'Arrière-plan';

  @override
  String get avatarColorPresetForeground => 'Premier plan atténué';

  @override
  String get accessibilityMoveUp => 'Déplacer vers le haut';

  @override
  String get accessibilityMoveDown => 'Déplacer vers le bas';

  @override
  String get accessibilityMoveFirst => 'Placer en premier';

  @override
  String get accessibilityMoveLast => 'Placer en dernier';

  @override
  String get calendarSidebarWidth => 'Largeur de la barre latérale';

  @override
  String get calendarSidebarWidthNarrow => 'Étroite';

  @override
  String get calendarSidebarWidthDefault => 'Par défaut';

  @override
  String get calendarSidebarWidthWide => 'Large';

  @override
  String get calendarDayEventEditSeries => 'Modifier la série';

  @override
  String get calendarDayEventSeriesScope =>
      'Les modifications s’appliquent à toutes les occurrences de cette série.';

  @override
  String get calendarDayEventSaveSeries => 'Enregistrer la série';

  @override
  String get calendarDayEventDeleteSeries => 'Supprimer la série';

  @override
  String get calendarOccurrenceScopeTitle =>
      'Appliquer les changements d’horaire à';

  @override
  String get calendarOccurrenceScopeInstance => 'Cette occurrence';

  @override
  String get calendarOccurrenceScopeFuture =>
      'Cette occurrence et les suivantes';

  @override
  String get calendarOccurrenceSeriesScope =>
      'L’état terminé s’applique à cette occurrence. Le titre, la description, le lieu, la priorité, la liste de contrôle, l’échéance, les rappels, la récurrence et les autres détails s’appliquent à toute la série.';

  @override
  String get calendarTaskUnavailable =>
      'Cette tâche n’est plus disponible. Fermez l’éditeur et sélectionnez-la à nouveau.';

  @override
  String get calendarPasteTask => 'Coller une tâche…';

  @override
  String get attachmentZoomIn => 'Zoom avant';

  @override
  String get attachmentZoomOut => 'Zoom arrière';

  @override
  String get attachmentFitImage => 'Ajuster l’image';

  @override
  String get attachmentEnterFullscreen => 'Passer en plein écran';

  @override
  String get attachmentExitFullscreen => 'Quitter le plein écran';

  @override
  String get attachmentAlreadyZoomedIn => 'Zoom maximal atteint';

  @override
  String get attachmentAlreadyZoomedOut => 'Zoom minimal atteint';

  @override
  String get attachmentImageNavigationHint =>
      'Utilisez les flèches pour déplacer l’image.';

  @override
  String get backgroundMessagingWaitingForNetwork => 'En attente du réseau';

  @override
  String get backgroundMessagingPartiallyConnected =>
      'Certains comptes de messagerie sont déconnectés';

  @override
  String get backgroundMessagingActionRequired =>
      'Ouvrez Axichat pour rétablir la messagerie';

  @override
  String get backgroundMessagingReconnecting => 'Reconnexion…';

  @override
  String chatsThruAccount(String address) {
    return 'Via : $address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return 'Lié via : $address';
  }

  @override
  String get calendarQuickAddTitle => 'Ajout rapide';

  @override
  String get calendarQuickAddMeeting => 'Ajouter une réunion rapidement';

  @override
  String get profileConnectChatAccounts =>
      'Connecter des comptes de discussion existants';

  @override
  String get profileConnectEmailAccounts =>
      'Connecter des comptes e-mail existants';

  @override
  String get calendarLinkFormatHint =>
      'Incluez le schéma du lien, par exemple https://example.com.';

  @override
  String get calendarLatitudeFormatHint => 'Degrés décimaux, de −90 à 90.';

  @override
  String get calendarLongitudeFormatHint => 'Degrés décimaux, de −180 à 180.';

  @override
  String get calendarCoordinatesInvalid =>
      'Saisissez les deux coordonnées dans les plages indiquées.';

  @override
  String get meetingTimedLabel => 'Avec horaires';

  @override
  String get meetingWhenLabel => 'Quand';

  @override
  String get meetingWhereLabel => 'Lieu et accès';

  @override
  String get meetingLocalAccountLabel => 'Votre compte';

  @override
  String get meetingAttendeesTitle => 'Participants';

  @override
  String get meetingYourResponseTitle => 'Répondre à l’invitation';

  @override
  String get meetingManageTitle => 'Gérer la réunion';

  @override
  String get meetingInvitationStatusLabel => 'Statut de l’invitation';

  @override
  String get meetingDisplayedTimeZoneLabel => 'Fuseau horaire affiché';

  @override
  String get meetingInvitationTimeZoneLabel => 'Fuseau horaire de l’invitation';

  @override
  String get meetingFloatingTimeLabel =>
      'Heure flottante (sans fuseau horaire)';

  @override
  String get meetingPrivateAttendanceHint =>
      'Votre participation est privée. Aucun e-mail ne sera envoyé.';

  @override
  String get meetingOrganizerNotNotified =>
      'Participation enregistrée. Organisateur non averti.';

  @override
  String get meetingAttendanceSaveFailed =>
      'Impossible d’enregistrer votre participation. Réessayez.';

  @override
  String get meetingAttendanceTitle => 'Votre participation';

  @override
  String get meetingOrganizerTitle => 'Organisateur';

  @override
  String get verificationAdvancedTitle => 'Chiffrement avancé';

  @override
  String get verificationCompareDescription =>
      'Ne marquez un appareil comme vérifié que si son empreinte correspond à celle que vous avez vérifiée en personne ou par un canal de confiance. Si vous vérifiez un appareil ici, vous devrez approuver sur cette installation les nouvelles empreintes associées à cette adresse.';

  @override
  String get verificationRefresh => 'Actualiser les appareils';

  @override
  String get verificationOwnDevices => 'Vos appareils';

  @override
  String get verificationContactDevices => 'Appareils du contact';

  @override
  String get verificationInactiveDevices => 'Appareils inactifs';

  @override
  String get verificationInactive => 'Inactif';

  @override
  String get verificationNeedsReview => 'À examiner';

  @override
  String get verificationAllowed => 'Autorisé, non vérifié';

  @override
  String get verificationBlocked => 'Bloqué';

  @override
  String get verificationCompromised => 'Compromis';

  @override
  String get verificationMarkVerified => 'Marquer comme vérifié';

  @override
  String get verificationAllowUnverified => 'Autoriser sans vérification';

  @override
  String get verificationBlock => 'Bloquer l’appareil';

  @override
  String get verificationRepair => 'Réparer le chiffrement';

  @override
  String get verificationKeyUnavailable =>
      'Clé de chiffrement indisponible. Actualisez les appareils pour réessayer.';

  @override
  String get verificationReviewNotice =>
      'Un nouvel appareil de chiffrement doit être examiné';

  @override
  String get messageErrorOmemoSessionRepairRequired =>
      'Impossible de déchiffrer ce message.';

  @override
  String get verificationRepairDescription =>
      'La réparation rétablit la session de chiffrement de cet appareil. Elle ne peut pas récupérer les messages qui n’ont jamais été chiffrés pour cet appareil.';

  @override
  String get verificationRepairRequested => 'Réparation demandée';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider (indisponible)';
  }

  @override
  String get emailProviderOther => 'Autre / domaine personnalisé';

  @override
  String get linkedXmppCredentialsRejected =>
      'Connexion refusée. Vérifiez l’adresse du compte et le mot de passe.';

  @override
  String get emailPresetMismatch =>
      'Choisissez le fournisseur de ce domaine ou un domaine personnalisé.';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain ne correspond pas au fournisseur $provider. Modifiez l’adresse ou le fournisseur.';
  }

  @override
  String get emailChooseProvider =>
      'Choisissez votre fournisseur de messagerie';

  @override
  String get emailProviderHelpLink => 'Configuration et aide du fournisseur';

  @override
  String get emailProviderGmailHelp =>
      'Utilisez un mot de passe d’application avec la validation en deux étapes. Certains comptes gérés ou sous Protection Avancée ne permettent pas d’en créer.';

  @override
  String get emailProviderFastmailHelp =>
      'Créez un mot de passe d’application autorisant le courrier. L’offre Basic n’inclut pas l’accès IMAP/SMTP.';

  @override
  String get emailProviderAppPasswordHelp =>
      'Créez un mot de passe pour cette application dans les paramètres de sécurité du fournisseur. Activez IMAP si nécessaire. Consultez ses instructions sur les restrictions de compte.';

  @override
  String get emailProviderEnableImapHelp =>
      'Activez IMAP et utilisez un mot de passe d’application si nécessaire. Vérifiez les serveurs de votre région dans le guide du fournisseur.';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP nécessite mail.com Premium et son activation dans les paramètres de la boîte. Utilisez un mot de passe d’application si nécessaire.';

  @override
  String get emailProviderZohoHelp =>
      'Ce préréglage utilise les serveurs américains de Zoho pour les comptes personnels. Pour les organisations ou une autre région, saisissez les serveurs indiqués dans Zoho Mail. Activez IMAP et vérifiez votre offre.';

  @override
  String get emailProviderTelekomHelp =>
      'Utilisez le mot de passe Telekom dédié aux logiciels de messagerie, différent du mot de passe web.';

  @override
  String get emailProviderPasswordHelp =>
      'Utilisez les identifiants indiqués par le fournisseur. Avec l’authentification à deux facteurs, un mot de passe d’application peut être nécessaire. Vérifiez le nom de connexion pour les alias et domaines personnalisés.';

  @override
  String get emailProviderMicrosoftUnsupported =>
      'Les connexions directes à Outlook et Microsoft 365 ne sont pas encore prises en charge. Vous pouvez transférer les messages entrants vers votre adresse axi.im. Cela ne synchronise pas la boîte d’origine.';

  @override
  String get emailProviderOtherHelp =>
      'Utilisez un fournisseur autorisant IMAP et SMTP par mot de passe avec TLS ou STARTTLS. Ouvrez les paramètres avancés et saisissez les serveurs indiqués par le fournisseur. La détection automatique est indisponible.';

  @override
  String get emailSetupPreset => 'Préréglage du fournisseur';

  @override
  String get emailSetupManual => 'Configuration manuelle';

  @override
  String get emailServerSettings => 'Paramètres des serveurs';

  @override
  String get emailIncomingServer => 'Courrier entrant (IMAP)';

  @override
  String get emailOutgoingServer => 'Courrier sortant (SMTP)';

  @override
  String get emailServerHost => 'Nom du serveur';

  @override
  String get emailServerPort => 'Port';

  @override
  String get emailServerUsername => 'Identifiant de connexion';

  @override
  String get emailSameCredentials =>
      'Utiliser le mot de passe entrant pour l’envoi';

  @override
  String get emailOutgoingPassword => 'Mot de passe du courrier sortant';

  @override
  String get emailAccountConfigured => 'Configuré';

  @override
  String get emailAccountConnecting => 'Connexion en cours';

  @override
  String get emailAccountOffline => 'Non connecté';

  @override
  String get emailAccountError => 'Erreur de connexion';

  @override
  String get emailSetupMissingOutgoingPassword =>
      'Saisissez le mot de passe du courrier sortant dans les paramètres avancés.';

  @override
  String get emailSetupInvalidSettings =>
      'Ouvrez les paramètres avancés et vérifiez les serveurs, ports, modes de sécurité et identifiants.';

  @override
  String get emailSetupNetworkError =>
      'Impossible de joindre le serveur. Vérifiez la connexion et les paramètres, puis réessayez.';

  @override
  String get emailSetupTimeout =>
      'Le délai de connexion a expiré. Vérifiez votre connexion Internet et les paramètres du serveur, puis réessayez.';

  @override
  String get emailSetupCertificateError =>
      'La connexion sécurisée n’a pas pu être vérifiée. Vérifiez le nom du serveur et le certificat auprès du fournisseur.';

  @override
  String get emailSetupStorageError =>
      'Impossible d’enregistrer les paramètres. Vérifiez l’espace disponible et réessayez.';

  @override
  String get emailInitializationError =>
      'Impossible d’ouvrir le stockage des e-mails sur cet appareil. Redémarrez Axichat et réessayez.';

  @override
  String get emailSetupBusy =>
      'Une autre opération de compte est en cours. Attendez sa fin.';

  @override
  String get emailSetupRecoveryRequired =>
      'L’opération de compte est toujours en cours. Son résultat est encore inconnu. Attendez avant toute autre modification. Si cela persiste, redémarrez Axichat et vérifiez les paramètres du compte.';

  @override
  String get emailAdvancedSettings => 'Paramètres avancés';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return 'Impossible de se connecter à $provider pour $address.';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return 'Problème de connexion à $provider pour $address.';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return 'Reconnectez-vous à $provider pour $address dans les paramètres des comptes e-mail.';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider ($address) : $message';
  }

  @override
  String get shareIntentTextTooLong =>
      'Le texte partagé est trop long. Sélectionnez moins de texte et partagez-le à nouveau.';

  @override
  String get shareIntentInvalidText =>
      'Le texte partagé contient des caractères non pris en charge. Partagez-le à nouveau depuis l’application d’origine.';

  @override
  String shareIntentTooManyAttachments(int count) {
    return 'Vous pouvez partager jusqu’à $count pièces jointes à la fois. Sélectionnez moins de fichiers et réessayez.';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      'Impossible de lire une ou plusieurs pièces jointes partagées. Partagez à nouveau les fichiers depuis l’application d’origine.';

  @override
  String get shareIntentPreparationFailed =>
      'Impossible d’ouvrir ce contenu partagé. Essayez de le partager à nouveau depuis l’application d’origine.';

  @override
  String get designPreviewTitle => 'Aperçu du design';

  @override
  String get designPreviewDescription =>
      'Comparez l’interface affinée au design actuel sur cet appareil.';

  @override
  String get designPreviewRefined => 'Interface affinée';

  @override
  String get chatAddSubject => 'Ajouter un objet';

  @override
  String get chatHideSubject => 'Masquer l’objet';

  @override
  String get recoverySendCodeAction => 'Envoyer le code de récupération';

  @override
  String get recoveryVerifyCodeAction => 'Vérifier le code';

  @override
  String get recoveryResetPasswordAction => 'Réinitialiser le mot de passe';

  @override
  String get attachmentVideoBack => 'Reculer de 10 secondes';

  @override
  String get attachmentVideoForward => 'Avancer de 10 secondes';

  @override
  String draftAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pièces jointes',
      one: '1 pièce jointe',
    );
    return '$_temp0';
  }

  @override
  String get toastExpand => 'Développer la notification';

  @override
  String get toastCollapse => 'Réduire la notification';

  @override
  String toastStackPosition(int position, int count) {
    return '$position sur $count';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return 'Le chiffrement a été interrompu, car un compte répertorie plus de $limit appareils. Le propriétaire du compte doit supprimer les appareils inutilisés avant une nouvelle tentative.';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut =>
      'La configuration du chiffrement a pris trop de temps. Réessayez.';

  @override
  String get notificationsPermissionDescription =>
      'Autorisez les notifications de messages sur cet appareil.';

  @override
  String get notificationsRestartAcknowledgement => 'Compris';

  @override
  String get meetingRequestResponsesDescription =>
      'Les invitations sont envoyées dans les deux cas.';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      'Voici les préférences de téléchargement des pièces jointes par défaut. Chaque discussion peut utiliser d’autres réglages.';

  @override
  String get attachmentCalendarShowSource =>
      'Afficher la source du calendrier (.ics)';

  @override
  String get attachmentCalendarHideSource => 'Masquer la source du calendrier';

  @override
  String get accountWebsitePlansAction => 'Voir les forfaits';

  @override
  String get accountWebsiteBillingAction => 'Gérer l’abonnement sur le site';

  @override
  String get settingsAllowOfflineAccess => 'Autoriser la connexion hors ligne';

  @override
  String get settingsAllowOfflineAccessDescription =>
      'Autorisez la connexion hors ligne uniquement sur les appareils de confiance.';

  @override
  String get settingsOfflineAccessRequiresRememberMe =>
      'Nécessite « Se souvenir de moi ».';

  @override
  String get settingsOfflineAccessUnavailable =>
      'La connexion enregistrée est indisponible sur cet appareil.';

  @override
  String get chatsFavoriteAdded => 'Ajouté aux favoris';

  @override
  String get chatsFavoriteRemoved => 'Retiré des favoris';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return 'Heure de l’invitation : $time ($zone)';
  }

  @override
  String get unknownSenderTitle => 'Expéditeur inconnu';

  @override
  String get messageRequestsTitle => 'Expéditeurs inconnus';

  @override
  String get messageRequestsEmpty => 'Aucun expéditeur inconnu';

  @override
  String get messageRequestMoveToRequests =>
      'Déplacer vers Expéditeurs inconnus';

  @override
  String get messageRequestUpdateFailed =>
      'Impossible de mettre à jour cette demande de message.';

  @override
  String get settingsUnknownSendersChats =>
      'Afficher les expéditeurs inconnus dans la boîte de réception';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return 'Si l’option est désactivée, les messages arrivent dans $destination.';
  }

  @override
  String messageRequestsWithCount(int count) {
    return 'Expéditeurs inconnus ($count)';
  }

  @override
  String get providerSpamNotSpam => 'Non indésirable';

  @override
  String get providerSpamPreview => 'Lire le message';

  @override
  String get providerSpamHide => 'Masquer le message';

  @override
  String get providerSpamMoveQueued =>
      'Déplacement en attente de la synchronisation de la boîte mail.';

  @override
  String get providerSpamMoveFailed =>
      'Le déplacement n’a pas pu aboutir pendant la synchronisation. Il reste en attente.';

  @override
  String get providerSpamMoveUnavailable =>
      'Cet e-mail ou son dossier spam est indisponible. Reconnectez la boîte dans les réglages, puis réessayez.';

  @override
  String get providerSpamMoveToSpam => 'Spam';

  @override
  String get spamSourceAxichat => 'Marqué comme indésirable dans Axichat';

  @override
  String get spamSourceProvider =>
      'Dans le dossier indésirable de votre fournisseur';

  @override
  String get hostedAccessAllowed =>
      'Envoi depuis les comptes e-mail externes activé';

  @override
  String get hostedAccessIncluded => 'L’envoi externe est inclus sans frais';

  @override
  String get hostedAccessRestricted =>
      'Envoi depuis les comptes e-mail externes indisponible pour ce compte';

  @override
  String get hostedAccessUnknown =>
      'Le droit d’envoi n’a pas encore été confirmé';

  @override
  String get hostedAccessSelfHosted =>
      'Toutes les fonctions du client sont activées';

  @override
  String get hostedAccessRefresh => 'Actualiser les droits';

  @override
  String get hostedAccessCredentialsRequired =>
      'Saisissez le mot de passe de votre compte axi.im pour vérifier le droit d’envoi. Les mots de passe des fournisseurs e-mail externes ne sont pas nécessaires.';

  @override
  String get hostedAccessAuthenticationFailed =>
      'Le mot de passe du compte a été refusé. Votre session de chat reste ouverte.';

  @override
  String get hostedAccessInvalidResponse =>
      'Le droit d’envoi n’a pas pu être vérifié car la réponse de facturation était invalide. Essayez de l’actualiser à nouveau.';

  @override
  String get hostedAccessBillingUnavailable =>
      'Le serveur Axichat ne peut pas vérifier le droit d’envoi pour le moment.';

  @override
  String get hostedAccessRateLimited =>
      'Trop de vérifications des droits. Patientez avant d’actualiser à nouveau.';

  @override
  String get hostedAccessTemporaryFailure =>
      'Le droit d’envoi n’a pas pu être vérifié. Réessayez lorsque vous serez connecté à Axichat.';

  @override
  String get hostedAccessSyncPending =>
      'Le prestataire de facturation n’a pas encore terminé la mise à jour de ce compte. Nous réessayerons bientôt.';

  @override
  String get hostedAccessMailPassword => 'Mot de passe e-mail axi.im';

  @override
  String get hostedAccessXmppPassword =>
      'Mot de passe du chat axi.im (uniquement s’il est différent)';

  @override
  String get chatActionReplyAll => 'Répondre à tous';

  @override
  String get chatReplyAllUnavailable =>
      'Les destinataires de la réponse n’ont pas pu être lus. Réessayez lorsque l’e-mail d’origine sera disponible.';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      'La suppression de votre compte Axichat ne résilie pas un abonnement Stripe distinct. Gérez cet abonnement séparément sur le site web. La suppression du compte ne dépend pas de la disponibilité de la facturation.';

  @override
  String get unknownSendersViewAll => 'Tout voir';

  @override
  String get unknownSendersDescription =>
      'Examinez les conversations avant de les ajouter à votre boîte de réception.';

  @override
  String get searchNoMatches => 'Aucun résultat.';

  @override
  String get chatMarkSenderSpam => 'Marquer l’expéditeur comme indésirable';

  @override
  String get unknownSenderPrivacy =>
      'Pour accepter, déplacez la conversation vers la boîte de réception ou répondez. Vos paramètres de confidentialité s’appliquent.';

  @override
  String get emailReaderContentUnavailable =>
      'L’e-mail d’origine est indisponible sur cet appareil. Reconnectez cette boîte mail ou ouvrez l’e-mail chez votre fournisseur.';

  @override
  String get emailReaderDownloadRequired =>
      'Téléchargez l’e-mail pour lire son contenu.';

  @override
  String get searchClear => 'Effacer la recherche';

  @override
  String get checkSendingAccess => 'Vérifier l’envoi d’e-mails';

  @override
  String get manageSendingAccess => 'Envoi d’e-mails';

  @override
  String get unknownSenderReplyNotice =>
      'Répondre déplace aussi cette conversation vers la boîte de réception.';

  @override
  String get spamNotSpamAxichat => 'Pas du spam dans Axichat';

  @override
  String get spamRestoreAxichatDescription =>
      'Ne filtre plus cet expéditeur pour votre compte principal. Le dossier Spam du fournisseur reste inchangé.';

  @override
  String get spamFilterSenderDescription =>
      'Filtre cet expéditeur pour votre compte principal dans Axichat. Les dossiers du fournisseur restent inchangés.';

  @override
  String get commonActionInProgress => 'Attendez la fin de l’action en cours.';

  @override
  String get commonActionUnavailable =>
      'Cette action est indisponible pour le moment.';

  @override
  String get chatNavigationFailed =>
      'Impossible de changer de conversation. Réessayez.';

  @override
  String get emailAddressedTo => 'Adressé à';

  @override
  String emailAddressedToValue(String address) {
    return 'Adressé à : $address';
  }

  @override
  String get emailRecipientSearchPlaceholder => 'Adresse e-mail ou +étiquette';

  @override
  String emailRecipientFindExact(String address) {
    return 'Rechercher les messages adressés à $address';
  }

  @override
  String get emailRecipientNoSuggestions =>
      'Aucune adresse correspondante dans le courrier téléchargé. Saisissez une adresse complète pour rechercher.';

  @override
  String get emailRecipientRules => 'Règles';

  @override
  String get emailRecipientRuleCreate => 'Créer une règle de dossier…';

  @override
  String get emailRecipientRuleEdit => 'Modifier la règle de dossier';

  @override
  String get emailRecipientRuleScope =>
      'Les e-mails reçus qui correspondent à la règle apparaissent dans ce dossier et restent dans leurs conversations.';

  @override
  String get emailRecipientRulesEmpty => 'Aucune règle de dossier.';

  @override
  String emailRecipientRuleDestination(String folder) {
    return 'Dossier : $folder';
  }

  @override
  String get emailRecipientRuleDisabled => 'Désactivée';

  @override
  String get emailRecipientMailboxUnavailable =>
      'La boîte de réception n’est plus configurée.';

  @override
  String get emailRecipientMailbox => 'Boîte de réception';

  @override
  String get emailRecipientMailboxChoose => 'Choisir une boîte';

  @override
  String get emailRecipientExactAddress => 'Adresse complète du destinataire';

  @override
  String get emailRecipientFolderChoose => 'Choisir un dossier';

  @override
  String get emailRecipientRuleEnabled => 'Activée';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return 'Afficher les e-mails correspondant à $address dans $folder.';
  }

  @override
  String get emailRecipientRuleSaveFailed =>
      'Impossible d’enregistrer la règle. Vérifiez l’adresse, la boîte et le dossier, puis réessayez.';

  @override
  String get emailRecipientFolderUnavailable => 'Dossier indisponible';

  @override
  String get emailRecipientFindMessages => 'Rechercher des messages';

  @override
  String get emailRecipientTo => 'À';

  @override
  String get emailFolderRuleHeader => 'Champ de l’adresse';

  @override
  String get emailRecipientRuleAddress => 'À ou Cc';

  @override
  String get emailRecipientCc => 'Cc';

  @override
  String get folderLoadMore => 'Charger plus';

  @override
  String get folderLoadMessagesFailed =>
      'Impossible de charger les messages. Réessayez.';

  @override
  String get chatPinRetention => 'Les messages épinglés durent 31 jours';

  @override
  String get draftHistoryLoading => 'Chargement des anciens brouillons…';

  @override
  String get draftHistoryLoadMore => 'Charger plus de brouillons';

  @override
  String get draftHistoryRetry => 'Réessayer de charger les anciens brouillons';

  @override
  String get draftSentStatusNotSynced => 'État d’envoi non synchronisé';

  @override
  String get folderLoadingMore => 'Chargement de plus de messages…';

  @override
  String get folderSearchOlder => 'Rechercher dans les anciens messages';

  @override
  String get chatMessageNoTextPreview => 'Aucun aperçu du texte';

  @override
  String get historyEmailTitle => 'Historique des e-mails';

  @override
  String get historyOlderAvailable => 'Historique supplémentaire disponible';

  @override
  String get historyOlderExhausted => 'Aucun message plus ancien';

  @override
  String get historyOlderUnknown => 'Historique restant inconnu';

  @override
  String get historyCheckingEmail => 'Vérification de l’historique des e-mails';

  @override
  String get historyImportingEmail => 'Importation des e-mails';

  @override
  String get emailSentAs => 'Envoyé sous le nom';

  @override
  String get emailRecipientRuleNoMailbox =>
      'Connectez un compte de messagerie pour créer une règle.';

  @override
  String get emailRecipientRuleConditions =>
      'Remplissez un ou deux champs. Au moins une adresse doit correspondre dans chaque champ rempli.';

  @override
  String get emailRecipientRuleRequired => 'Obligatoire';

  @override
  String get emailRecipientRuleAddressHint => 'Adresse e-mail ou étiquette';

  @override
  String get emailRecipientRuleExampleTag => 'achats';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+achats@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return 'Saisissez $tag ou +$tag pour filtrer sur $example.';
  }
}
