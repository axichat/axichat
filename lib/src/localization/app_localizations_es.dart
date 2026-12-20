// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get emailSenderImagePreferenceSaveFailed =>
      'No se pudo guardar la preferencia de imágenes para este remitente.';

  @override
  String get syncedSettingOffline =>
      'Vuelve a conectar esta cuenta para cambiar este ajuste.';

  @override
  String get syncedContactOffline =>
      'Vuelve a conectar esta cuenta para modificar los contactos.';

  @override
  String get emailExternalImagesHidden => 'Las imágenes externas están ocultas';

  @override
  String get emailShowImagesOnce => 'Mostrar una vez';

  @override
  String get emailAlwaysShowSenderImages =>
      'Mostrar siempre para este remitente';

  @override
  String get attachmentUseDefaults => 'Usar valores predeterminados';

  @override
  String get attachmentDocumentsLabel => 'Documentos';

  @override
  String get attachmentArchivesLabel => 'Archivos comprimidos';

  @override
  String attachmentDefaultTypes(String types) {
    return 'Tipos de archivo predeterminados: $types';
  }

  @override
  String get attachmentNoAutoDownloads => 'Sin descargas automáticas';

  @override
  String get attachmentRequestRestriction =>
      'Mueve esta conversación a la bandeja de entrada para descargar archivos adjuntos.';

  @override
  String get attachmentSpamRestriction =>
      'Los archivos adjuntos no están disponibles en Spam.';

  @override
  String get attachmentBlockRestriction =>
      'Desbloquea esta conversación para descargar archivos adjuntos.';

  @override
  String get attachmentImagesInChatsHint =>
      'Descargar automáticamente las imágenes de la bandeja de entrada, incluidas las de nuevos remitentes.';

  @override
  String get recipientProtocolConflict =>
      'Elimina este destinatario antes de elegir otro método de envío.';

  @override
  String get recipientsPreferEmail => 'Preferir correo';

  @override
  String get recipientsPreferXmpp => 'Preferir XMPP';

  @override
  String get recipientProtocolFixed =>
      'Esta conversación ya usa otro método de envío.';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return 'No se puede bloquear a $address mediante $protocol.';
  }

  @override
  String get blocklistBlockOn => 'Bloquear en';

  @override
  String get blocklistOwnXmppAddress =>
      'No puedes bloquear tu propia dirección XMPP en esta cuenta.';

  @override
  String get blocklistAllMyAccounts => 'Todas mis cuentas';

  @override
  String get blocklistAddresses => 'Direcciones';

  @override
  String get historySentLabel => 'Enviados';

  @override
  String historyChecked(int n) {
    return '$n revisados';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '$n/$total revisados';
  }

  @override
  String get historyProviderSentFolder =>
      'El proveedor la identifica como Enviados';

  @override
  String get historyFolderListHelp => '¿Qué carpetas se muestran?';

  @override
  String get historyCountHelp => '¿Por qué difieren las cifras?';

  @override
  String get historySkippedHelp =>
      'Estos correos no se añadieron a ninguna conversación. Es posible que el contenido no se pueda leer, que no se reconozcan las direcciones o que falte confirmar la dirección del remitente.';

  @override
  String historyStoredCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n mensajes en este dispositivo',
      one: '1 mensaje en este dispositivo',
      zero: 'Todavía no hay mensajes en este dispositivo',
    );
    return '$_temp0';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return 'Carpeta de enviados actual: $folder';
  }

  @override
  String get historyUseFolder => 'Usar esta carpeta';

  @override
  String get historyFolderOptions =>
      'La bandeja de entrada se importa por separado. Se muestran las demás carpetas accesibles, salvo las marcadas como Papelera, Spam, Borradores, Todos o Destacados. Las otras carpetas se quedan en el servidor.';

  @override
  String get historyXmppCheckedHelp =>
      'El archivo también puede contener confirmaciones de lectura, actualizaciones de chats y mensajes ya guardados.';

  @override
  String get historyEmailCheckedHelp =>
      'Los mensajes guardados en este dispositivo no se importan de nuevo.';

  @override
  String historyImportedTotal(int n) {
    return '$n importados';
  }

  @override
  String get historySyncFailed => 'Error al sincronizar el historial';

  @override
  String get historyRetry => 'Reintentar la importación';

  @override
  String get historyInboxLabel => 'Bandeja de entrada';

  @override
  String get historyNoSentFolder => 'Carpeta de enviados no disponible';

  @override
  String get historyReviewAliases => 'Revisar alias';

  @override
  String get historySelectSentFolder => 'Elegir carpeta de enviados';

  @override
  String get historySentUnavailable =>
      'No hay ninguna carpeta de enviados disponible para importar.';

  @override
  String historyConfirmAlias(String address) {
    return 'Usar $address como alias en el historial de este buzón';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return 'El dominio $domain está bloqueado. Gestiona esta regla en Ajustes → Lista de bloqueados.';
  }

  @override
  String get blocklistManage => 'Gestionar bloqueos';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return 'Se quitó el bloqueo de $address ($scope).';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return 'Se quitó el bloqueo de $address ($scope). Sigue bloqueado en $remaining.';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => 'Lista de correo';

  @override
  String get homeTabNew => 'Nuevos';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return 'Se aplica a $mailbox.';
  }

  @override
  String get emailGlobalBlockManagement =>
      'Este remitente está bloqueado en todas tus cuentas de correo. Gestiona la regla en Ajustes → Lista de bloqueos.';

  @override
  String get blocklistChooseTarget => 'Elegir dónde bloquear';

  @override
  String get blocklistSaveFailed =>
      'El servidor aplicó el cambio. No se pudo guardar la lista de bloqueos en este dispositivo.';

  @override
  String get emailBlockAllAccountsDescription =>
      'Se aplica a este remitente en todas tus cuentas de correo en Axichat.';

  @override
  String get emailBlockRuleChanged =>
      'Ha cambiado el ajuste de bloqueo guardado.';

  @override
  String get emailBlockProjectionPending =>
      'Guardado en Axichat. Los cambios de los buzones están pendientes de sincronización.';

  @override
  String get spamSourceProviderShort => 'Spam del proveedor';

  @override
  String get spamSourceAxichatShort => 'Regla de spam de Axichat';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count cuentas de envío';
  }

  @override
  String get draftSendingAccountUnselected => 'Cuenta de envío sin seleccionar';

  @override
  String get senderNotSaved => 'No está en tus contactos';

  @override
  String get senderSaved => 'Guardado en Contactos';

  @override
  String get senderInChats => 'En la bandeja de entrada';

  @override
  String get senderActionUnavailable =>
      'Esta acción no está disponible para esta cuenta.';

  @override
  String get senderContactRequired =>
      'Elimina este contacto antes de mover la conversación a Remitentes desconocidos.';

  @override
  String get senderContactUpdateFailed =>
      'No se pudo actualizar este contacto.';

  @override
  String get providerSpamMovedToInbox =>
      'Movido a la bandeja de entrada del buzón.';

  @override
  String get providerSpamMovedToSpam =>
      'Movido a la carpeta de spam del buzón.';

  @override
  String get spamProviderStillFiltered =>
      'Esta conversación sigue filtrada en Axichat.';

  @override
  String messageRequestsSummary(int conversations, int unread) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations conversaciones',
      one: '1 conversación',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unread,
      locale: localeName,
      other: '$unread mensajes sin leer',
      one: '1 mensaje sin leer',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get chatAxichatInviteAddCompact => 'Añadir invitación de Axichat';

  @override
  String get conversationAccountXmppOnly => 'Solo XMPP';

  @override
  String get recipientTransportsMixed => 'Mixto';

  @override
  String get recipientModeConflict =>
      'Mueve o elimina primero los destinatarios de la otra sección.';

  @override
  String recipientMoveToTransport(String transport) {
    return 'Mover a $transport';
  }

  @override
  String get noSendingAccountForRecipients =>
      'Ninguna cuenta puede contactar con todos los destinatarios.';

  @override
  String get conversationAccountEmailOnly => 'Solo correo';

  @override
  String get conversationAccountMixedTransports =>
      'Destinatarios mixtos no admitidos';

  @override
  String get conversationAccountDisabled => 'Desactivada en Ajustes';

  @override
  String get conversationAccountSignInRequired => 'Vuelve a iniciar sesión';

  @override
  String get conversationAccountAccessUnknown =>
      'No se pudo confirmar el permiso para enviar correo';

  @override
  String get conversationAccountPlanRestricted =>
      'El permiso de envío externo no está disponible';

  @override
  String get conversationAccountCurrent => 'Actual';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return '¿Quitar $chatTitle de la lista de chats? Los mensajes se conservarán salvo que elijas eliminarlos también.';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '¿Quitar # chats de la lista? Los mensajes se conservarán salvo que elijas eliminarlos también.',
      one:
          '¿Quitar 1 chat de la lista? Los mensajes se conservarán salvo que elijas eliminarlos también.',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => 'Permiso de envío';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => 'No disponible';

  @override
  String get settingsSubscriptionManagement =>
      'Gestiona tu suscripción en axi.chat.';

  @override
  String get chatSettingsChattingWith => 'Conversando con';

  @override
  String get chatSettingsSendingFrom => 'Enviando desde';

  @override
  String get linkedAccountsPushNotice =>
      'Las notificaciones de cuentas conectadas dependen de que este dispositivo compruebe si hay mensajes nuevos.';

  @override
  String get meetingConferenceLabel => 'Acceso en línea';

  @override
  String get meetingConferenceLinkLabel => 'Enlace de vídeo o llamada';

  @override
  String get meetingJoinConference => 'Unirse a la reunión';

  @override
  String get meetingDialInLabel => 'Acceso telefónico';

  @override
  String get meetingEventPageLabel => 'Página del evento';

  @override
  String get meetingConferenceInvalid =>
      'Introduce un enlace de llamada válido y completo.';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return '¿Eliminar $chatTitle y sus mensajes solo de este dispositivo?';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '¿Eliminar # chats y sus mensajes solo de este dispositivo?',
      one: '¿Eliminar 1 chat y sus mensajes solo de este dispositivo?',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => 'Tareas completadas ocultas.';

  @override
  String get calendarCompletedTasksShown => 'Tareas completadas visibles.';

  @override
  String get calendarNothingToUndo => 'No hay cambios que deshacer.';

  @override
  String get calendarNothingToRedo => 'No hay cambios que rehacer.';

  @override
  String get calendarAlreadyOnToday =>
      'El calendario ya muestra el día de hoy.';

  @override
  String get chatDeleteForMe => 'Eliminar en este dispositivo';

  @override
  String get chatDeleteForMeConfirm =>
      '¿Eliminar este mensaje de este dispositivo? Permanecerá en tus otros dispositivos.';

  @override
  String get chatDeleteEmail => 'Eliminar correo';

  @override
  String get chatMailboxDeletionUnavailable =>
      'No se ha podido identificar la copia de este correo en el buzón.';

  @override
  String get chatDeleteEmailConfirm =>
      '¿Eliminar este correo de este dispositivo y de tu buzón? Las copias descargadas en otros dispositivos pueden permanecer.';

  @override
  String get chatDeletionSuccess => 'Mensaje eliminado.';

  @override
  String get chatDeletionFailed =>
      'No se pudo eliminar el mensaje. Inténtalo de nuevo.';

  @override
  String get notificationChannelTransfers => 'Transferencias';

  @override
  String get calendarPriorityLabel => 'Prioridad';

  @override
  String get keyboardShortcutNextControl => 'Control siguiente';

  @override
  String get keyboardShortcutPreviousControl => 'Control anterior';

  @override
  String get keyboardShortcutNextRegion => 'Sección siguiente';

  @override
  String get keyboardShortcutPreviousRegion => 'Sección anterior';

  @override
  String get keyboardShortcutMoveWithinList => 'Navegar por listas y menús';

  @override
  String get keyboardShortcutCloseSurface => 'Cerrar menú o diálogo';

  @override
  String get keyboardShortcutAddRecipient => 'Añadir destinatario';

  @override
  String get chatAxichatInviteAction => 'Invitar a Axichat';

  @override
  String get chatAxichatInvitePrompt => 'Invitar a Axichat';

  @override
  String get chatAxichatInviteAdd => 'Añadir texto de invitación';

  @override
  String get chatAxichatInviteDismiss => 'Ocultar sugerencia de invitación';

  @override
  String chatAxichatInviteBody(String url) {
    return 'Escríbeme en Axichat: $url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed =>
      'No se pudo actualizar tu preferencia de invitación. Inténtalo de nuevo.';

  @override
  String get calendarReminderInactiveStart =>
      'Inactivo hasta que se establezca una hora de inicio.';

  @override
  String get calendarReminderInactiveDeadline =>
      'Inactivo hasta que se establezca una fecha límite.';

  @override
  String get calendarReminderSelectionInactive =>
      'Los recordatorios permanecen inactivos en las tareas sin la hora de inicio o fecha límite correspondiente.';

  @override
  String get meetingLocalRemindersTitle => 'Tus recordatorios';

  @override
  String get meetingReminderSaveFailed =>
      'No se pudieron guardar tus recordatorios. Inténtalo de nuevo.';

  @override
  String get meetingEndedReadOnly =>
      'La reunión ha terminado. Ya no puedes modificarla.';

  @override
  String get meetingReminderNotSaved =>
      'Los cambios en tus recordatorios no se guardaron antes de que terminara la reunión.';

  @override
  String get meetingReviewOutdated =>
      'La reunión cambió durante la revisión. Revísala de nuevo antes de enviar.';

  @override
  String get meetingPreviousSendCompleted =>
      'Correo anterior entregado para su envío';

  @override
  String get meetingPreviousSendFailed => 'Envío anterior: fallido';

  @override
  String get meetingPreviousSendNotAttempted => 'Envío anterior: no intentado';

  @override
  String get meetingFloatingTimeZoneHint =>
      'Déjalo vacío para usar una hora sin zona horaria.';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => 'Archivo';

  @override
  String get desktopMenuEdit => 'Edición';

  @override
  String get desktopMenuView => 'Vista';

  @override
  String get desktopMenuWindow => 'Ventana';

  @override
  String get desktopMenuSettings => 'Configuración…';

  @override
  String get commonUndo => 'Deshacer';

  @override
  String get commonRedo => 'Rehacer';

  @override
  String get homeTabChats => 'Conversaciones';

  @override
  String get homeTabContacts => 'Contactos';

  @override
  String get homeBottomNavHome => 'Inicio';

  @override
  String get homeTabDrafts => 'Borradores';

  @override
  String get homeTabFolders => 'Carpetas';

  @override
  String get homeTabImportant => 'Importantes';

  @override
  String get homeTabSpam => 'Correo no deseado';

  @override
  String get homeTabBlocked => 'Bloqueados';

  @override
  String get homeFoldersCustomComingSoon =>
      'Las carpetas personalizadas llegarán pronto';

  @override
  String get folderPickerTitle => 'Agregar a carpeta';

  @override
  String get folderPickerEmpty => 'Crea una carpeta para guardar este mensaje.';

  @override
  String get folderPickerAddFailed =>
      'No se pudo agregar este mensaje a la carpeta.';

  @override
  String get folderPickerUpdateFailed => 'No se pudo actualizar esta carpeta.';

  @override
  String get folderPickerRuleDerived => 'Aplicado por regla de contacto';

  @override
  String get folderSystemReceipts => 'Recibos';

  @override
  String get folderSystemMarketing => 'Marketing';

  @override
  String get folderSystemNewsletters => 'Boletines';

  @override
  String get folderCreateTitle => 'Nueva carpeta';

  @override
  String get folderCreateAction => 'Crear';

  @override
  String get folderCreateAndAddAction => 'Crear y agregar';

  @override
  String get folderCreateFailed => 'No se pudo crear esta carpeta.';

  @override
  String get folderNameLabel => 'Nombre de carpeta';

  @override
  String get folderNameEmptyError => 'Ingresa un nombre de carpeta.';

  @override
  String get folderNameReservedError => 'Ese nombre de carpeta está reservado.';

  @override
  String get folderNameDuplicateError =>
      'Ya existe una carpeta con ese nombre.';

  @override
  String get folderNameTooLongError =>
      'Los nombres de carpeta deben tener 128 bytes o menos.';

  @override
  String get folderMessagesEmpty => 'Todavía no hay mensajes en esta carpeta';

  @override
  String get folderRemoveMessage => 'Quitar de carpeta';

  @override
  String get folderRemoveMessageFailed =>
      'No se pudo quitar este mensaje de la carpeta.';

  @override
  String get contactFolderRuleAction => 'Archivar elementos entrantes en...';

  @override
  String get contactFolderRuleMessagesAction =>
      'Archivar mensajes entrantes en...';

  @override
  String get contactFolderRuleEmailsAction =>
      'Archivar correos entrantes en...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction =>
      'Archivar mensajes y correos entrantes en...';

  @override
  String get contactFolderRuleTitle =>
      'Archivar elementos entrantes en carpeta';

  @override
  String get contactFolderRuleMessagesTitle =>
      'Archivar mensajes entrantes en carpeta';

  @override
  String get contactFolderRuleEmailsTitle =>
      'Archivar correos entrantes en carpeta';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle =>
      'Archivar mensajes y correos entrantes en carpeta';

  @override
  String get contactFolderRuleClear => 'Borrar regla';

  @override
  String get contactFolderRuleFailed =>
      'No se pudo actualizar la regla de carpeta de este contacto.';

  @override
  String get homeNoModules => 'No hay módulos disponibles';

  @override
  String get homeRailShowMenu => 'Mostrar menú';

  @override
  String get homeRailHideMenu => 'Ocultar menú';

  @override
  String get homeSplitResizeLeftPane => 'Cambiar tamaño del panel izquierdo';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return 'Ancho del panel izquierdo: $percent %';
  }

  @override
  String get homeRailCalendar => 'Calendario';

  @override
  String get homeSyncTooltip => 'Sincronizar ahora';

  @override
  String get homeSearchPlaceholderTabs => 'Buscar pestañas';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return 'Buscar $tab';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder =>
      'Buscar mensajes en este dispositivo';

  @override
  String homeSearchFilterLabel(Object filter) {
    return 'Filtro: $filter';
  }

  @override
  String get blocklistFilterAll => 'Todos bloqueados';

  @override
  String get draftsFilterAll => 'Todos los borradores';

  @override
  String get draftsFilterAttachments => 'Con archivos adjuntos';

  @override
  String get chatsFilterAll => 'Todos los chats';

  @override
  String get chatsFilterContacts => 'Contactos';

  @override
  String get chatsFilterNonContacts => 'No contactos';

  @override
  String get chatsFilterXmppOnly => 'Solo XMPP';

  @override
  String get chatsFilterEmailOnly => 'Solo correo';

  @override
  String get chatsFilterHidden => 'Ocultos';

  @override
  String get spamFilterAll => 'Todo el spam';

  @override
  String get spamFilterEmail => 'Correo';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => 'Solo directos';

  @override
  String get chatFilterAllWithContact => 'Todo con el contacto';

  @override
  String get chatSearchMessages => 'Buscar mensajes';

  @override
  String get chatSearchOnDeviceEmailPlaceholder =>
      'Buscar correo en este dispositivo';

  @override
  String get chatSearchSortNewestFirst => 'Más recientes primero';

  @override
  String get chatSearchSortOldestFirst => 'Más antiguos primero';

  @override
  String get chatSearchAnySubject => 'Cualquier asunto';

  @override
  String get chatSearchExcludeSubject => 'Excluir asunto';

  @override
  String get chatSearchImportantOnly => 'Solo importantes';

  @override
  String get chatSearchFailed => 'Búsqueda fallida';

  @override
  String get chatSearchInProgress => 'Buscando…';

  @override
  String get chatSearchEmptyPrompt =>
      'Las coincidencias aparecerán en la conversación.';

  @override
  String get chatSearchNoMatches =>
      'Sin coincidencias. Ajusta filtros o intenta otra consulta.';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count coincidencias mostradas.',
      one: '$count coincidencia mostrada.',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return 'Importa el historial de correo desde $location para incluir correo más antiguo.';
  }

  @override
  String filterTooltip(Object label) {
    return 'Filtrar • $label';
  }

  @override
  String get chatSearchClose => 'Cerrar búsqueda';

  @override
  String get chatEmailWebViewTipTitle => 'Ver correo completo';

  @override
  String get chatEmailWebViewTipDescription =>
      'Toca la burbuja del mensaje para abrir la vista completa del correo.';

  @override
  String get commonSearch => 'Buscar';

  @override
  String get commonClear => 'Limpiar';

  @override
  String get commonCancel => 'Cancelar';

  @override
  String get commonConnect => 'Conectar';

  @override
  String get commonSort => 'Orden';

  @override
  String get commonFilter => 'Filtro';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label: $value';
  }

  @override
  String get spamEmpty => 'Aún no hay spam';

  @override
  String get spamMoveToInbox => 'No es spam';

  @override
  String get spamMoveToastTitle => 'Actualizado';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat ya no marca $chatTitle como spam.';
  }

  @override
  String get chatSpamUpdateFailed => 'Error al actualizar el estado de spam.';

  @override
  String chatSpamSent(Object chatTitle) {
    return 'Se envió $chatTitle a spam.';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return 'Se eliminó el filtro del remitente de $chatTitle.';
  }

  @override
  String get chatSpamReportedTitle => 'Reportado';

  @override
  String get chatSpamRestoredTitle => 'Restaurado';

  @override
  String get chatMembersLoading => 'Cargando miembros';

  @override
  String get chatMembersLoadingEllipsis => 'Cargando miembros…';

  @override
  String get chatAttachmentConfirmTitle => '¿Cargar adjunto?';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return 'Carga solo adjuntos de remitentes de confianza.\n\n¿Cargar adjuntos de $sender?';
  }

  @override
  String get chatAttachmentConfirmButton => 'Cargar';

  @override
  String get attachmentGalleryRosterTrustLabel =>
      'Descargar archivos automáticamente de este usuario';

  @override
  String get attachmentGalleryRosterTrustHint =>
      'Puedes desactivarlo más tarde en los ajustes del chat.';

  @override
  String get attachmentGalleryChatTrustLabel =>
      'Permitir siempre los archivos adjuntos en este chat';

  @override
  String get attachmentGalleryChatTrustHint =>
      'Puedes desactivarlo más tarde en los ajustes del chat.';

  @override
  String get attachmentGalleryRosterErrorTitle =>
      'No se pudo añadir el contacto';

  @override
  String get attachmentGalleryRosterErrorMessage =>
      'Se descargó este archivo adjunto una vez, pero las descargas automáticas siguen desactivadas.';

  @override
  String get attachmentGalleryErrorMessage =>
      'No se pudieron cargar los archivos adjuntos.';

  @override
  String get attachmentGallerySortFilterLabel => 'Orden';

  @override
  String get attachmentGalleryTypeFilterLabel => 'Tipo';

  @override
  String get attachmentGallerySourceFilterLabel => 'Origen';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter: $value';
  }

  @override
  String get attachmentGalleryAllLabel => 'Todos';

  @override
  String get attachmentGalleryImagesLabel => 'Imágenes';

  @override
  String get attachmentGalleryVideosLabel => 'Vídeos';

  @override
  String get attachmentGalleryFilesLabel => 'Archivos';

  @override
  String get attachmentGallerySentLabel => 'Enviado';

  @override
  String get attachmentGalleryReceivedLabel => 'Recibido';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => 'Vista de cuadrícula';

  @override
  String get attachmentGalleryLayoutListLabel => 'Vista de lista';

  @override
  String get attachmentGallerySortNameAscLabel => 'Nombre A-Z';

  @override
  String get attachmentGallerySortNameDescLabel => 'Nombre Z-A';

  @override
  String get attachmentGallerySortSizeAscLabel => 'Tamaño de menor a mayor';

  @override
  String get attachmentGallerySortSizeDescLabel => 'Tamaño de mayor a menor';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder =>
      'Buscar adjuntos en este dispositivo';

  @override
  String get chatOpenLinkTitle => '¿Abrir enlace externo?';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return '¿Abrir esta dirección?\n$url\n\nDestino: $host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return 'Revisa esta dirección con atención antes de abrirla:\n$url\n\nDestino: $host';
  }

  @override
  String get chatOpenLinkConfirm => 'Abrir enlace';

  @override
  String chatInvalidLink(Object url) {
    return 'Enlace no válido: $url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return 'No se puede abrir $host';
  }

  @override
  String get chatSaveAsDraft => 'Guardar como borrador';

  @override
  String get chatDraftUnavailable =>
      'Los borradores no están disponibles en este momento.';

  @override
  String get chatDraftMissingContent =>
      'Añade un mensaje, asunto o adjunto antes de guardar.';

  @override
  String get chatDraftSaved => 'Guardado en Borradores.';

  @override
  String get chatDraftSaveFailed =>
      'No se pudo guardar el borrador. Intenta de nuevo.';

  @override
  String get chatInvitePermissionDenied =>
      'No tienes permiso para invitar usuarios a esta sala.';

  @override
  String get chatInviteDomainRestricted =>
      'Las invitaciones están limitadas al dominio de tu cuenta.';

  @override
  String get chatInviteAlreadyMember => 'El usuario ya es miembro.';

  @override
  String get chatInviteSent => 'Invitación enviada.';

  @override
  String get chatInviteSendFailed => 'No se pudo enviar la invitación.';

  @override
  String get chatInviteRevoked => 'Invitación revocada';

  @override
  String get chatInviteRevokeFailed => 'No se pudo revocar la invitación.';

  @override
  String get chatInviteJoinSuccess => 'Te uniste a la sala.';

  @override
  String get chatInviteJoinFailed => 'No se pudo unir a la sala.';

  @override
  String get chatNicknameUpdated => 'Apodo actualizado.';

  @override
  String get chatNicknameUpdateFailed => 'No se pudo cambiar el apodo.';

  @override
  String get chatLeaveRoomFailed => 'No se pudo salir de la sala.';

  @override
  String get chatDestroyRoomFailed => 'No se pudo eliminar la sala.';

  @override
  String get chatRoomAvatarPermissionDenied =>
      'No tienes permiso para actualizar el avatar de la sala.';

  @override
  String get chatRoomAvatarUpdated => 'Avatar de la sala actualizado.';

  @override
  String get chatRoomAvatarUpdateFailed =>
      'No se pudo actualizar el avatar de la sala.';

  @override
  String get chatPinPermissionDenied =>
      'No tienes permiso para fijar mensajes en esta sala.';

  @override
  String get chatMessageSentAgain => 'Mensaje enviado de nuevo.';

  @override
  String get chatMessageForwarded => 'Mensaje reenviado.';

  @override
  String get chatMessageForwardFailed => 'No se pudo reenviar el mensaje.';

  @override
  String get chatMessageAddedToFolder => 'Mensaje agregado a la carpeta.';

  @override
  String get chatMessageAddToFolderFailed =>
      'No se pudo agregar el mensaje a la carpeta.';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return 'Se solicitó $action para $nickname.';
  }

  @override
  String get chatModerationFailed =>
      'No se pudo completar esa acción. Revisa los permisos o la conexión.';

  @override
  String get chatAttachmentInaccessible =>
      'El archivo seleccionado no es accesible.';

  @override
  String get chatAttachmentFailed => 'No se pudo adjuntar el archivo.';

  @override
  String get chatAttachmentView => 'Ver';

  @override
  String get chatAttachmentRetry => 'Reintentar subida';

  @override
  String get chatAttachmentRemove => 'Eliminar adjunto';

  @override
  String get commonClose => 'Cerrar';

  @override
  String get toastWhoopsTitle => 'Uy';

  @override
  String get toastHeadsUpTitle => 'Atención';

  @override
  String get toastAllSetTitle => 'Listo';

  @override
  String get chatRoomMembers => 'Miembros de la sala';

  @override
  String get chatCloseSettings => 'Cerrar ajustes';

  @override
  String get chatSettings => 'Ajustes del chat';

  @override
  String get chatEmptySearch => 'Sin coincidencias';

  @override
  String get chatEmptyMessages => 'Sin mensajes';

  @override
  String get chatNoMessagePreview => 'Sin vista previa del mensaje';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      'El correo tarda más de lo habitual en cargar. Comprueba tu conexión. Si faltan correos antiguos, usa Importar historial de correo en Ajustes → Datos.';

  @override
  String get chatComposerEmailHint => 'Enviar mensaje de correo';

  @override
  String get chatComposerEmailWatermark => 'Enviado desde Axichat';

  @override
  String get chatComposerDropFiles => 'Suelta archivos';

  @override
  String get chatTransportChoiceTitle => 'Elegir cómo enviar';

  @override
  String chatTransportChoiceMessage(Object address) {
    return '¿Cómo quieres enviar el mensaje a $address?';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => 'Enviar mensaje';

  @override
  String chatComposerFromHint(Object address) {
    return 'Enviando desde $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle =>
      '¿Iniciar un mensaje nuevo?';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      'Esta respuesta no puede conservar de forma fiable el hilo de correo al enviarse desde la cuenta seleccionada. Puedes quitar la cita y enviarla como un mensaje nuevo.';

  @override
  String get chatCrossAccountReplyStartNew => 'Iniciar mensaje nuevo';

  @override
  String get chatComposerEmptyMessage => 'El mensaje no puede estar vacío.';

  @override
  String get chatComposerEmailUnavailable =>
      'El envío de correo no está disponible en este chat.';

  @override
  String get chatComposerFileUploadUnavailable =>
      'La carga de archivos no está disponible en este servidor.';

  @override
  String get chatComposerSelectRecipient =>
      'Selecciona al menos un destinatario.';

  @override
  String get chatComposerEmailRecipientUnavailable =>
      'El correo no está disponible para uno o más destinatarios.';

  @override
  String get chatComposerEmailAttachmentRecipientRequired =>
      'Agrega un destinatario de correo para enviar archivos adjuntos.';

  @override
  String get chatComposerDraftRecipientsUnavailable =>
      'No se pudieron resolver los destinatarios de este borrador.';

  @override
  String get chatComposerSendFailed =>
      'No se pudo enviar el mensaje. Inténtalo de nuevo.';

  @override
  String composerSendFailedTo(String names) {
    return 'No se pudo enviar a $names.';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return 'No se pudo confirmar el envío a $names.';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return 'No se intentó el envío a $names.';
  }

  @override
  String get chatComposerPartialSendWarning =>
      'Es posible que parte del contenido ya se haya enviado. Volver a enviar este borrador puede crear duplicados.';

  @override
  String get chatComposerAttachmentBundleFailed =>
      'No se pudieron agrupar los archivos adjuntos. Inténtalo de nuevo.';

  @override
  String get chatEmailOfflineRetryMessage =>
      'El correo está sin conexión. Reintenta cuando la sincronización se recupere.';

  @override
  String get chatEmailOfflineDraftsFallback =>
      'El correo está sin conexión. Los mensajes se guardarán en Borradores hasta que vuelva la conexión.';

  @override
  String get chatEmailSyncRefreshing =>
      'La sincronización de correo se está actualizando...';

  @override
  String get chatEmailSyncFailed =>
      'La sincronización de correo falló. Inténtalo de nuevo.';

  @override
  String get chatReadOnly => 'Solo lectura';

  @override
  String get chatUnarchivePrompt => 'Desarchiva para enviar nuevos mensajes.';

  @override
  String get chatEmojiPicker => 'Selector de emojis';

  @override
  String get emojiSkinTone => 'Tono de piel';

  @override
  String get emojiSkinToneAsShown => 'Como se muestra';

  @override
  String get emojiSkinToneLight => 'Claro';

  @override
  String get emojiSkinToneMediumLight => 'Medio claro';

  @override
  String get emojiSkinToneMedium => 'Medio';

  @override
  String get emojiSkinToneMediumDark => 'Medio oscuro';

  @override
  String get emojiSkinToneDark => 'Oscuro';

  @override
  String get emojiNoRecents => 'No hay emojis recientes';

  @override
  String get emojiCategoryRecent => 'Recientes';

  @override
  String get emojiCategorySmileys => 'Caras y personas';

  @override
  String get emojiCategoryAnimals => 'Animales y naturaleza';

  @override
  String get emojiCategoryFoods => 'Comida y bebida';

  @override
  String get emojiCategoryActivities => 'Actividades';

  @override
  String get emojiCategoryTravel => 'Viajes y lugares';

  @override
  String get emojiCategoryObjects => 'Objetos';

  @override
  String get emojiCategorySymbols => 'Símbolos';

  @override
  String get emojiCategoryFlags => 'Banderas';

  @override
  String get emojiBackspace => 'Retroceso';

  @override
  String get calendarLocationHistorySuggestion => 'De tus tareas';

  @override
  String get calendarLocationSuggestedSuggestion => 'Sugerido';

  @override
  String get chatShowingDirectOnly => 'Mostrando solo directos';

  @override
  String get chatShowingAll => 'Mostrando todos los mensajes';

  @override
  String get chatMuteNotifications => 'Silenciar notificaciones';

  @override
  String get chatEnableNotifications => 'Activar notificaciones';

  @override
  String get chatMoveToInbox => 'Mover a bandeja de entrada';

  @override
  String get chatReportSpam => 'Marcar como spam';

  @override
  String get chatInvite => 'Invitación';

  @override
  String get chatReactionsNone => 'Aún no hay reacciones';

  @override
  String get chatReactionsPrompt =>
      'Toca una reacción para añadir o quitar la tuya';

  @override
  String get chatReactionsPick => 'Elige un emoji para reaccionar';

  @override
  String get chatMucReferencePending =>
      'Esperando la confirmación de la sala antes de que las respuestas, fijaciones y reacciones estén disponibles.';

  @override
  String get chatMucReferenceUnavailable =>
      'Las respuestas, fijaciones y reacciones estarán disponibles cuando la sala confirme este mensaje.';

  @override
  String get chatActionReply => 'Responder';

  @override
  String get chatActionForward => 'Reenviar';

  @override
  String get chatActionResend => 'Reenviar';

  @override
  String get chatActionSendAgain => 'Enviar de nuevo...';

  @override
  String get chatActionEdit => 'Editar';

  @override
  String get chatActionRevoke => 'Revocar';

  @override
  String get chatActionCopy => 'Copiar';

  @override
  String get chatActionCopySubject => 'Copiar asunto';

  @override
  String get chatActionShare => 'Compartir';

  @override
  String get chatActionAddToCalendar => 'Agregar al calendario';

  @override
  String get chatCalendarTaskCopyActionLabel => 'Copiar al calendario';

  @override
  String get chatCalendarTaskImportConfirmTitle => '¿Agregar al calendario?';

  @override
  String get chatCalendarTaskImportConfirmMessage =>
      'Esta tarea proviene del chat. Agrégala a tu calendario para administrarla o editarla.';

  @override
  String get chatCalendarTaskImportConfirmLabel => 'Agregar al calendario';

  @override
  String get chatCalendarTaskImportCancelLabel => 'Ahora no';

  @override
  String get chatCalendarTaskCopyUnavailableMessage =>
      'El calendario no está disponible.';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage =>
      'La tarea ya fue agregada.';

  @override
  String get chatCalendarTaskCopySuccessMessage => 'Tarea copiada.';

  @override
  String get chatActionDetails => 'Detalles';

  @override
  String get chatActionSelect => 'Seleccionar';

  @override
  String get chatActionReact => 'Reaccionar';

  @override
  String get chatContactRenameAction => 'Renombrar';

  @override
  String get chatContactEditAction => 'Editar contacto';

  @override
  String get chatContactRenameTooltip => 'Renombrar contacto';

  @override
  String get chatVerifiedServerAnnouncementTooltip =>
      'Anuncio verificado del servidor';

  @override
  String get chatContactRenameTitle => 'Renombrar contacto';

  @override
  String get chatContactRenameDescription =>
      'Elige cómo quieres ver el nombre de este contacto.';

  @override
  String get chatContactRenamePlaceholder => 'Nombre para mostrar';

  @override
  String get chatContactRenameReset => 'Restablecer al valor predeterminado';

  @override
  String get chatContactRenameSave => 'Guardar';

  @override
  String get chatContactRenameSuccess => 'Nombre para mostrar actualizado';

  @override
  String get chatContactRenameFailure => 'No se pudo renombrar el contacto';

  @override
  String get chatComposerSemantics => 'Entrada de mensaje';

  @override
  String get draftSaved => 'Borrador guardado';

  @override
  String get draftAutosaved => 'Guardado';

  @override
  String get draftAutosaving => 'Guardando automáticamente…';

  @override
  String get draftAutosave => 'Autoguardar';

  @override
  String get draftErrorTitle => 'Ups';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': 'Azul',
      'gray': 'Gris',
      'green': 'Verde',
      'neutral': 'Neutro',
      'orange': 'Naranja',
      'red': 'Rojo',
      'rose': 'Rosa',
      'slate': 'Pizarra',
      'stone': 'Piedra',
      'violet': 'Violeta',
      'yellow': 'Amarillo',
      'zinc': 'Zinc',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => 'Nombre del plan no disponible';

  @override
  String get draftEmptyTitle => 'Borrador vacío';

  @override
  String settingsOverridesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count excepciones de chat',
      one: '1 excepción de chat',
    );
    return '$_temp0';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return 'Nombre de remitente predeterminado: $name';
  }

  @override
  String get chatEncryptionSummary =>
      'Cifra el texto y los archivos con OMEMO.';

  @override
  String get emailRecipientRulesIntro =>
      'Agrupa el correo entrante por la dirección de De, Para o Cc.';

  @override
  String get draftNoRecipients => 'Sin destinatarios';

  @override
  String get draftSeparateEmails =>
      'Cada destinatario recibe un correo por separado.';

  @override
  String get draftSeparateEmailsMixed =>
      'Cada destinatario de correo recibe un mensaje por separado.';

  @override
  String get draftSubjectSemantics => 'Asunto del correo';

  @override
  String get draftSubjectHintOptional => 'Asunto (opcional)';

  @override
  String get draftMessageSemantics => 'Cuerpo del mensaje';

  @override
  String get draftMessageHint => 'Mensaje';

  @override
  String get draftSendingStatus => 'Enviando...';

  @override
  String get draftSendingEllipsis => 'Enviando…';

  @override
  String get draftSend => 'Enviar borrador';

  @override
  String get emailSendConfirmTitle => 'Revisar correo antes de enviar';

  @override
  String get emailSendConfirmMessage =>
      'Confirma los destinatarios y el cuerpo abajo antes de enviar.';

  @override
  String get emailSendConfirmRecipientsLabel => 'Destinatarios';

  @override
  String get emailSendConfirmBodyLabel => 'Cuerpo';

  @override
  String get emailSendConfirmEmptyBody => '(Sin cuerpo)';

  @override
  String get emailSendConfirmDontShowAgain => 'No volver a mostrar';

  @override
  String get draftDiscard => 'Descartar';

  @override
  String get draftGoBack => 'Volver';

  @override
  String get conversationSendingAccount => 'Cuenta de envío';

  @override
  String get conversationChooseAccount => 'Elegir cuenta de envío';

  @override
  String get conversationOpenWith => 'Abrir con';

  @override
  String get conversationAccountUnavailable => 'Cuenta no disponible';

  @override
  String conversationPrincipalOnly(String account) {
    return 'Esta acción solo está disponible a través de $account. No se admiten cuentas vinculadas.';
  }

  @override
  String get chatSettingsSafety => 'Seguridad';

  @override
  String get draftSave => 'Guardar borrador';

  @override
  String get recipientOpenGroupChat =>
      'Abre el chat de grupo para enviar un mensaje allí.';

  @override
  String get draftGroupUnsupported =>
      'No se pueden guardar borradores de chats grupales.';

  @override
  String get draftDuplicate => 'Duplicar borrador';

  @override
  String get draftDuplicated => 'Borrador duplicado.';

  @override
  String get draftDuplicateFailed => 'No se pudo duplicar el borrador.';

  @override
  String get draftUnsavedChangesTitle => 'Cambios sin guardar';

  @override
  String get draftAttachmentInaccessible =>
      'El archivo seleccionado no es accesible.';

  @override
  String get draftAttachmentFailed => 'No se pudo adjuntar el archivo.';

  @override
  String get draftDiscarded => 'Borrador descartado.';

  @override
  String get draftDiscardFailed =>
      'No se pudo descartar el borrador. Inténtalo de nuevo.';

  @override
  String get draftSendFailed => 'No se pudo enviar el borrador.';

  @override
  String get draftSendInProgress =>
      'Este borrador aún se está enviando. Espera a que termine el envío actual antes de volver a abrirlo o modificarlo.';

  @override
  String get draftConflictTitle => 'Elige qué borrador conservar';

  @override
  String get draftConflictDescription =>
      'Este borrador cambió en varios dispositivos. Elige una versión completa. Las versiones no se combinarán.';

  @override
  String get draftConflictDiscardedVersion => 'Borrador descartado';

  @override
  String get draftConflictSentVersion => 'Borrador enviado';

  @override
  String get draftConflictKeepVersion => 'Conservar esta versión';

  @override
  String get draftConflictChanged =>
      'El conflicto cambió. Revisa las versiones más recientes.';

  @override
  String get draftConflictUnavailable =>
      'El conflicto del borrador no está disponible. Inténtalo de nuevo.';

  @override
  String get draftConflictSendBlocked =>
      'Vuelve a abrir este borrador y revísalo antes de enviarlo.';

  @override
  String get draftSyncPayloadTooLarge => 'Demasiado grande para sincronizar';

  @override
  String get draftSyncAttachmentUnavailable => 'Archivo adjunto no disponible';

  @override
  String get messageXmppContentTooLong =>
      'Este mensaje es demasiado grande para enviarlo por XMPP. Acorta el mensaje o el contenido citado.';

  @override
  String get messageEmailSubjectTooLong =>
      'El asunto del correo es demasiado largo. Acórtalo antes de enviarlo.';

  @override
  String get messageReactionLimitReached =>
      'Has alcanzado el límite de reacciones para este mensaje. Elimina una de tus reacciones antes de añadir otra.';

  @override
  String get draftSyncFailed => 'No se pudo sincronizar';

  @override
  String draftLastModified(String timestamp) {
    return 'Última modificación: $timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry =>
      'Cierra este borrador y vuelve a intentar la sincronización.';

  @override
  String get draftSyncRetryFailed =>
      'No se pudo reintentar la sincronización del borrador.';

  @override
  String get draftSearchOlder => 'Buscar en borradores anteriores';

  @override
  String get draftLoadOlder => 'Cargar borradores anteriores';

  @override
  String get draftHistoryPageChecked => 'Borradores anteriores revisados';

  @override
  String get draftHistoryCheckAgain => 'No se encontraron más borradores';

  @override
  String get draftHistoryLoadFailed =>
      'No se pudieron cargar los borradores anteriores';

  @override
  String get draftRefreshIncomplete =>
      'Aún no se han cargado algunas actualizaciones de borradores.';

  @override
  String get draftHistoryReconnect =>
      'Vuelve a conectarte para cargar borradores anteriores.';

  @override
  String get draftHistoryUnavailable =>
      'El historial de borradores no está disponible para esta cuenta.';

  @override
  String get emailSubmissionUnknown =>
      'Axichat no pudo confirmar si se envió este correo. Volver a enviarlo podría crear un duplicado.';

  @override
  String get emailSubmissionLocalRecordFailed =>
      'El correo se aceptó para su envío, pero Axichat no pudo guardar su estado en este dispositivo.';

  @override
  String get draftOpen => 'Abrir borrador';

  @override
  String get draftPartialSendNotice =>
      'Es posible que parte del contenido ya se haya enviado. Volver a enviar este borrador puede crear duplicados.';

  @override
  String get draftSent => 'Enviado';

  @override
  String get draftSentClearFailed =>
      'Se envió, pero no se pudo borrar el borrador guardado. Descártalo antes de seguir escribiendo.';

  @override
  String get draftValidationNoContent => 'Agrega un asunto, mensaje o adjunto';

  @override
  String draftFileMissing(Object path) {
    return 'El archivo ya no existe en $path.';
  }

  @override
  String get draftAttachmentPreview => 'Vista previa';

  @override
  String get draftRemoveAttachment => 'Eliminar adjunto';

  @override
  String get draftNoAttachments => 'Aún no hay adjuntos';

  @override
  String get draftAttachmentsLabel => 'Adjuntos';

  @override
  String get draftAddAttachment => 'Agregar adjunto';

  @override
  String draftTaskDue(Object date) {
    return 'Vence $date';
  }

  @override
  String get draftTaskNoSchedule => 'Sin horario';

  @override
  String get draftTaskUntitled => 'Tarea sin título';

  @override
  String get chatBack => 'Atrás';

  @override
  String get chatErrorLabel => 'Error';

  @override
  String get chatSelfTitle => 'Yo';

  @override
  String get chatSenderYou => 'Tú';

  @override
  String get chatInviteAlreadyInRoom => 'Ya estás en esta sala.';

  @override
  String get chatInviteWrongAccount => 'La invitación no es para esta cuenta.';

  @override
  String get chatShareNoText => 'El mensaje no tiene texto para compartir.';

  @override
  String get chatShareFallbackSubject => 'Mensaje de Axichat';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return 'Compartido desde $chatTitle';
  }

  @override
  String get chatCalendarNoText =>
      'El mensaje no tiene texto para añadir al calendario.';

  @override
  String get chatCalendarUnavailable =>
      'El calendario no está disponible en este momento.';

  @override
  String get chatCopyNoText =>
      'Los mensajes seleccionados no tienen texto para copiar.';

  @override
  String get chatCopySuccessMessage => 'Copiado al portapapeles';

  @override
  String get chatShareSelectedNoText =>
      'Los mensajes seleccionados no tienen texto para compartir.';

  @override
  String get chatForwardInviteForbidden =>
      'Las invitaciones no se pueden reenviar.';

  @override
  String get chatForwardedMessageHeader => 'Mensaje reenviado';

  @override
  String get chatForwardedFromLabel => 'De';

  @override
  String get chatForwardedDateLabel => 'Fecha';

  @override
  String get chatForwardedSubjectLabel => 'Asunto';

  @override
  String get chatAddToCalendarNoText =>
      'Los mensajes seleccionados no tienen texto para añadir al calendario.';

  @override
  String get chatComposerAttachmentWarning =>
      'Los archivos adjuntos grandes se envían por separado a cada destinatario y pueden tardar más en entregarse.';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'destinatarios',
      one: 'destinatario',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return 'El asunto \"$subject\" no se pudo enviar a $count $recipientLabel.';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return 'No se pudo enviar a $count $recipientLabel.';
  }

  @override
  String get chatFanOutRetry => 'Reintentar';

  @override
  String get chatSubjectSemantics => 'Asunto del correo';

  @override
  String get chatSubjectHint => 'Asunto';

  @override
  String get chatCollapseLongEmails => 'Contraer correos largos';

  @override
  String get chatExpandLongEmails => 'Expandir correos largos';

  @override
  String get chatAttachmentTooltip => 'Adjuntos';

  @override
  String get chatImportantMessagesTooltip => 'Mensajes importantes';

  @override
  String get chatPinnedMessagesTooltip => 'Mensajes fijados';

  @override
  String get chatPinnedMessagesTitle => 'Mensajes fijados';

  @override
  String get chatAddMessageToFolder => 'Agregar a carpeta...';

  @override
  String get chatPinMessage => 'Fijar mensaje';

  @override
  String get chatUnpinMessage => 'Desfijar mensaje';

  @override
  String get chatPinMessageUnavailable => 'Este mensaje aún no se puede fijar.';

  @override
  String get chatMessageAlreadyPinned => 'Ya está fijado.';

  @override
  String get chatMessagePinned => 'Mensaje fijado.';

  @override
  String get chatMessageUnpinned => 'Mensaje desfijado.';

  @override
  String get chatPinnedEmptyState => 'Aún no hay mensajes fijados.';

  @override
  String get chatPinnedLoadFailure =>
      'No se pudieron cargar los mensajes fijados.';

  @override
  String get chatPinnedMissingMessage =>
      'El mensaje fijado no está disponible.';

  @override
  String get chatPinnedNoticeBanner => 'Nuevo mensaje fijado';

  @override
  String get importantMessagesEmpty => 'Todavía no hay mensajes importantes';

  @override
  String get chatSendMessageTooltip => 'Enviar mensaje';

  @override
  String get chatBlockAction => 'Bloquear';

  @override
  String get chatReactionMore => 'Más';

  @override
  String get chatQuotedNoContent => '(sin contenido)';

  @override
  String get chatReplyingTo => 'RESP.:';

  @override
  String get chatReplyingToComposer => 'Respondiendo a...';

  @override
  String get chatForwardPrefix => 'RV:';

  @override
  String get chatCancelReply => 'Cancelar respuesta';

  @override
  String get chatMessageRetracted => '(retirado)';

  @override
  String get chatMessageEdited => '(editado)';

  @override
  String get chatGuestAttachmentsDisabled =>
      'Los archivos adjuntos están desactivados en la vista previa.';

  @override
  String get chatGuestSubtitle =>
      'Vista previa de invitado • Guardado localmente';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count más',
      one: '+1 más',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => 'Contraer';

  @override
  String recipientsSemantics(int count, Object state) {
    return 'Destinatarios $count, $state';
  }

  @override
  String get recipientsStateCollapsed => 'contraído';

  @override
  String get recipientsStateExpanded => 'expandido';

  @override
  String get recipientsHintExpand => 'Pulsar para expandir';

  @override
  String get recipientsHintCollapse => 'Pulsar para contraer';

  @override
  String get recipientsHeaderTitle => 'Enviar a...';

  @override
  String get recipientsFallbackLabel => 'Destinatario';

  @override
  String get recipientsAddHint => 'Agregar...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return 'Quitar a $recipient';
  }

  @override
  String get chatGuestScriptWelcome =>
      'Bienvenido a Axichat: chat, correo y calendario en un solo lugar.';

  @override
  String get chatGuestScriptExternalQuestion =>
      'Se ve limpio. ¿Puedo enviar mensajes a personas que no usan Axichat?';

  @override
  String get chatGuestScriptExternalAnswer =>
      'Sí: envía correos con formato de chat a Gmail, Outlook, Tuta y más. Si ambos usan Axichat también obtienen chats grupales, reacciones, acuses de entrega y más.';

  @override
  String get chatGuestScriptOfflineQuestion =>
      '¿Funciona sin conexión o en modo invitado?';

  @override
  String get chatGuestScriptOfflineAnswer =>
      'Sí: la funcionalidad sin conexión está integrada y el calendario funciona incluso en modo invitado sin cuenta ni internet.';

  @override
  String get chatGuestScriptKeepUpQuestion =>
      '¿Cómo me ayuda a mantenerme al día?';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      'Nuestro calendario ofrece programación explícita, matriz de Eisenhower, arrastrar y soltar y recordatorios para que te concentres en lo importante.';

  @override
  String get chatGuestScriptBubbleTip =>
      'Pulsa una burbuja de mensaje para abrir opciones como reenviar, responder y reaccionar.';

  @override
  String get calendarAddTaskTitle => 'Agregar tarea';

  @override
  String get calendarTaskNameRequired => 'Nombre de la tarea *';

  @override
  String get calendarTaskNameHint => 'Nombre de la tarea';

  @override
  String get calendarDescriptionHint => 'Descripción (opcional)';

  @override
  String get calendarLocationHint => 'Ubicación (opcional)';

  @override
  String get calendarScheduleLabel => 'Programar';

  @override
  String get calendarDeadlineLabel => 'Fecha límite';

  @override
  String get calendarInlineReminderDeadlineRequired =>
      'Elige una fecha y hora límite.';

  @override
  String get calendarRepeatLabel => 'Repetir';

  @override
  String get calendarCancel => 'Cancelar';

  @override
  String get calendarAddTaskAction => 'Agregar tarea';

  @override
  String get calendarSelectionMode => 'Modo de selección';

  @override
  String get calendarExit => 'Salir';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tareas seleccionadas',
      one: '# tarea seleccionada',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => 'Acciones';

  @override
  String get calendarSetPriority => 'Establecer prioridad';

  @override
  String get calendarClearSelection => 'Limpiar selección';

  @override
  String get calendarExportSelected => 'Exportar seleccionadas';

  @override
  String get calendarDeleteSelected => 'Eliminar seleccionadas';

  @override
  String get calendarBatchEdit => 'Edición en lote';

  @override
  String get calendarBatchTitle => 'Título';

  @override
  String get calendarBatchTitleHint =>
      'Establece el título para las tareas seleccionadas';

  @override
  String get calendarBatchDescription => 'Descripción';

  @override
  String get calendarBatchDescriptionHint =>
      'Define la descripción (deja en blanco para limpiar)';

  @override
  String get calendarBatchLocation => 'Ubicación';

  @override
  String get calendarBatchLocationHint =>
      'Define la ubicación (deja en blanco para limpiar)';

  @override
  String get calendarApplyChanges => 'Aplicar cambios';

  @override
  String get calendarAdjustTime => 'Ajustar hora';

  @override
  String get calendarSelectionRequired =>
      'Selecciona tareas antes de aplicar cambios.';

  @override
  String get calendarSelectionNone =>
      'Selecciona tareas para exportar primero.';

  @override
  String get calendarSelectionChangesApplied =>
      'Cambios aplicados a las tareas seleccionadas.';

  @override
  String get calendarSelectionNoPending =>
      'No hay cambios pendientes por aplicar.';

  @override
  String get calendarSelectionTitleBlank => 'El título no puede estar vacío.';

  @override
  String get calendarSelectionUnsavedChangesTitle =>
      'Cambios de selección pendientes';

  @override
  String get calendarSelectionUnsavedChangesMessage =>
      '¿Aplicar cambios antes de salir del modo de selección?';

  @override
  String get calendarSelectionDiscardChanges => 'Descartar';

  @override
  String get calendarExportReady => 'Exportación guardada.';

  @override
  String calendarExportFailed(Object error) {
    return 'No se pudo exportar las tareas seleccionadas: $error';
  }

  @override
  String get commonBack => 'Atrás';

  @override
  String get commonGoBack => 'Volver';

  @override
  String get authVerifyPasswordAction => 'Verificar contraseña';

  @override
  String get emailEncryptionEnableAction => 'Activar cifrado';

  @override
  String get emailEncryptionChooseKeyAction => 'Elegir configuración de clave';

  @override
  String get composeTitle => 'Redactar';

  @override
  String get draftComposeMessage => 'Redactar un mensaje';

  @override
  String get draftCompose => 'Redactar';

  @override
  String get draftNewMessage => 'Mensaje nuevo';

  @override
  String get draftRestore => 'Restaurar';

  @override
  String get draftRestoreAction => 'Restaurar desde borrador';

  @override
  String get draftForwardConvertAction => 'Editar como texto sin formato';

  @override
  String get draftForwardRemoveText => 'Quitar el texto reenviado';

  @override
  String get draftMinimize => 'Minimizar';

  @override
  String get draftUndo => 'Deshacer';

  @override
  String get draftRedo => 'Rehacer';

  @override
  String get draftExpand => 'Expandir';

  @override
  String get draftExitFullscreen => 'Salir de pantalla completa';

  @override
  String get draftCloseComposer => 'Cerrar el editor';

  @override
  String get draftsEmpty => 'Aún no hay borradores';

  @override
  String get draftsEmptyWithAttachments =>
      'No hay borradores con archivos adjuntos';

  @override
  String get draftsDeleteConfirm => '¿Eliminar borrador?';

  @override
  String get draftNoSubject => '(sin asunto)';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count destinatarios',
      one: '1 destinatario',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => 'Creando tu cuenta…';

  @override
  String get authSecuringLogin => 'Asegurando tu inicio de sesión…';

  @override
  String get authLoggingIn => 'Iniciando sesión…';

  @override
  String get authCancelLogin => 'Cancelar inicio de sesión';

  @override
  String get authToggleSignup => '¿Nuevo? Regístrate';

  @override
  String get authToggleLogin => '¿Ya registrado? Inicia sesión';

  @override
  String get authGuestCalendarCta => 'Probar Calendario (Modo invitado)';

  @override
  String get authLogin => 'Iniciar sesión';

  @override
  String get authRememberMeLabel => 'Recordarme en este dispositivo';

  @override
  String get authSignUp => 'Registrarse';

  @override
  String get authToggleSelected => 'Selección actual';

  @override
  String authToggleSelectHint(Object label) {
    return 'Activa para seleccionar $label';
  }

  @override
  String get authUsername => 'Nombre de usuario';

  @override
  String get authUsernameRequired => 'Introduce un nombre de usuario';

  @override
  String get authUsernameRules =>
      'Usa entre 4 y 20 caracteres. Empieza con una letra minúscula (a–z) y continúa con minúsculas, números (0–9), puntos, guiones bajos o guiones.';

  @override
  String get authUsernameCaseInsensitive => 'Usa letras minúsculas.';

  @override
  String get authPassword => 'Contraseña';

  @override
  String get authPasswordConfirm => 'Confirmar contraseña';

  @override
  String get authPasswordRequired => 'Introduce una contraseña';

  @override
  String authPasswordMaxLength(Object max) {
    return 'Debe tener $max caracteres o menos';
  }

  @override
  String get authPasswordsMismatch => 'Las contraseñas no coinciden';

  @override
  String get authPasswordPending => 'Comprobando seguridad de la contraseña';

  @override
  String get authPasswordStrength => 'Fortaleza de la contraseña';

  @override
  String get authPasswordBreached =>
      'Esta contraseña ha aparecido en una filtración de datos.';

  @override
  String get authPasswordSafetyUnavailable =>
      'No se pudo comprobar la seguridad de la contraseña.';

  @override
  String get authPasswordStrengthNone => 'Ninguna';

  @override
  String get authPasswordStrengthWeak => 'Débil';

  @override
  String get authPasswordStrengthMedium => 'Media';

  @override
  String get authPasswordStrengthStronger => 'Más fuerte';

  @override
  String get authPasswordRiskAcknowledgement => 'Entiendo el riesgo';

  @override
  String get authPasswordRiskError =>
      'Marca la casilla de arriba para continuar.';

  @override
  String get authPasswordRiskAllowBreach =>
      'Permitir esta contraseña aunque apareció en una filtración.';

  @override
  String get authPasswordRiskAllowWeak =>
      'Permitir esta contraseña aunque se considere débil.';

  @override
  String get authPasswordRiskAllowUnavailable =>
      'Permitir esta contraseña aunque no se pudo comprobar si apareció en una filtración.';

  @override
  String get authSignupPending => 'Esperando registro';

  @override
  String get authLoginPending => 'Esperando inicio de sesión';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      'Bienvenido a la próxima evolución de la mensajería y el correo electrónico.\n\nAxichat todavía está bajo el radar, así que los límites de almacenamiento son actualmente bajos y los mensajes solo se conservan en el servidor durante 31 días. Los límites se ampliarán con el tiempo. Reporta bugs en https://github.com/axichat/axichat/issues.\n\nHay muchas funciones disponibles al tocar las burbujas de mensaje. Toca esta.\n\nPara una entrega fiable de mensajes, recomendamos activar las notificaciones en segundo plano desde la pantalla de Configuración.';

  @override
  String get signupTitle => 'Registrarse';

  @override
  String get signupAccountChoiceTitle => 'Crear una cuenta';

  @override
  String get signupAccountChoiceDescription =>
      'Crea tu cuenta de axi.im en axi.chat y vuelve aquí para iniciar sesión.';

  @override
  String get signupCreateOnWebsite => 'Crear cuenta en axi.chat';

  @override
  String get signupUseAnotherServer => 'Usar otro servidor';

  @override
  String get signupStepUsername => 'Elige un nombre de usuario';

  @override
  String get signupStepPassword => 'Crea una contraseña';

  @override
  String get signupStepCaptcha => 'Verifica el captcha';

  @override
  String get signupStepSetup => 'Configuración';

  @override
  String signupErrorPrefix(Object message) {
    return 'Error de registro: $message';
  }

  @override
  String get signupChooseServer => 'Elegir servidor';

  @override
  String get signupCustomEndpointRequired =>
      'Elige un servidor para continuar.';

  @override
  String get signupRegisterPrefix => 'Crea tu cuenta de axi.im en ';

  @override
  String get signupRegisterFormSuffix =>
      ' y luego inicia sesión aquí. O elige un servidor personalizado.';

  @override
  String get signupCustomServerDomainRequired =>
      'Introduce el dominio de un servidor personalizado.';

  @override
  String get authCustomServerTrailingDot =>
      'Elimina el punto al final del dominio del servidor.';

  @override
  String get signupCaptchaUnavailable => 'Captcha no disponible';

  @override
  String get signupCaptchaChallenge => 'Desafío captcha';

  @override
  String get signupCaptchaFailed =>
      'No se pudo cargar el captcha. Reintenta con recargar.';

  @override
  String get signupCaptchaLoading => 'Cargando captcha';

  @override
  String get signupCaptchaInstructions =>
      'Introduce los caracteres que aparecen en esta imagen de captcha.';

  @override
  String get signupCaptchaReload => 'Recargar captcha';

  @override
  String get signupCaptchaReloadHint =>
      'Obtén otra imagen captcha si no puedes leer esta.';

  @override
  String get signupCaptchaPlaceholder => 'Introduce el texto de arriba';

  @override
  String get signupCaptchaValidation => 'Introduce el texto de la imagen';

  @override
  String get signupContinue => 'Continuar';

  @override
  String get signupProgressLabel => 'Progreso de registro';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return 'Paso $current de $total: $currentLabel. $percent% completado.';
  }

  @override
  String get signupProgressSection => 'Configuración de la cuenta';

  @override
  String get signupPasswordStrength => 'Fortaleza de la contraseña';

  @override
  String get signupPasswordBreached =>
      'Esta contraseña aparece en una base de datos filtrada.';

  @override
  String get signupStrengthNone => 'Ninguna';

  @override
  String get signupStrengthWeak => 'Débil';

  @override
  String get signupStrengthMedium => 'Media';

  @override
  String get signupStrengthStronger => 'Más fuerte';

  @override
  String get signupRiskAcknowledgement => 'Entiendo el riesgo';

  @override
  String get signupRiskError => 'Marca la casilla de arriba para continuar.';

  @override
  String get signupRiskAllowBreach =>
      'Permitir esta contraseña aunque apareció en una filtración.';

  @override
  String get signupRiskAllowWeak =>
      'Permitir esta contraseña aunque se considere débil.';

  @override
  String get signupCaptchaErrorMessage =>
      'No se puede cargar el captcha.\nToca refrescar para intentarlo de nuevo.';

  @override
  String get signupAvatarRenderError => 'No se pudo generar ese avatar.';

  @override
  String get signupAvatarLoadError => 'No se pudo cargar ese avatar.';

  @override
  String get signupAvatarReadError => 'No se pudo leer esa imagen.';

  @override
  String get signupAvatarOpenError => 'No se pudo abrir ese archivo.';

  @override
  String get signupAvatarInvalidImage => 'Ese archivo no es una imagen válida.';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return 'El avatar debe ser menor de $kilobytes KB.';
  }

  @override
  String get signupAvatarProcessError => 'No se pudo procesar esa imagen.';

  @override
  String get signupAvatarEdit => 'Editar avatar';

  @override
  String get signupAvatarUploadImage => 'Subir imagen';

  @override
  String get signupAvatarUpload => 'Subir';

  @override
  String get signupAvatarShuffle => 'Mezclar predeterminado';

  @override
  String get signupAvatarMenuDescription =>
      'Publicaremos el avatar cuando se cree tu cuenta XMPP.';

  @override
  String get avatarSaveAvatar => 'Guardar avatar';

  @override
  String get avatarUseThis => 'Establecer avatar';

  @override
  String get signupAvatarBackgroundColor => 'Color de fondo';

  @override
  String get signupAvatarDefaultsTitle => 'Avatares predeterminados';

  @override
  String get signupAvatarCategoryAbstract => 'Abstracto';

  @override
  String get signupAvatarCategoryScience => 'Ciencia';

  @override
  String get signupAvatarCategorySports => 'Deportes';

  @override
  String get signupAvatarCategoryMusic => 'Música';

  @override
  String get notificationsRestartTitle =>
      'Reinicia la app para activar las notificaciones';

  @override
  String get notificationsRestartSubtitle =>
      'Los permisos están activados. Cierra y vuelve a abrir Axichat para recibir mensajes en segundo plano.';

  @override
  String get notificationsMessageToggle => 'Notificaciones en segundo plano';

  @override
  String get notificationsPermissionEnabled =>
      'Las notificaciones están permitidas en este dispositivo.';

  @override
  String get notificationsPermissionDisabled =>
      'Las notificaciones no están permitidas en este dispositivo.';

  @override
  String get notificationsPermissionEnable => 'Activar notificaciones';

  @override
  String get notificationsPermissionSettings =>
      'Abrir ajustes de notificaciones';

  @override
  String get notificationsPermissionFailed =>
      'No se pudo actualizar el permiso de notificaciones. Inténtalo de nuevo.';

  @override
  String get notificationsRequiresRestart =>
      'Sigue recibiendo mensajes cuando Axichat está en segundo plano.';

  @override
  String get notificationsDialogTitle => 'Activar notificaciones de mensajes';

  @override
  String get notificationsDialogIgnore => 'Ahora no';

  @override
  String get notificationsDialogContinue => 'Activar notificaciones';

  @override
  String get notificationsDialogDescription =>
      'Sigue recibiendo mensajes mientras Axichat está en segundo plano. Puedes silenciar chats individuales más adelante.';

  @override
  String get calendarAdjustStartMinus => 'Inicio -15 min';

  @override
  String get calendarAdjustStartPlus => 'Inicio +15 min';

  @override
  String get calendarAdjustEndMinus => 'Fin -15 min';

  @override
  String get calendarAdjustEndPlus => 'Fin +15 min';

  @override
  String get calendarCopyToClipboardAction => 'Copiar al portapapeles';

  @override
  String calendarCopyLocation(Object location) {
    return 'Ubicación: $location';
  }

  @override
  String get calendarTaskCopied => 'Tarea copiada';

  @override
  String get calendarTaskCopiedPasteInstructionPointer =>
      'Tarea copiada. Haz clic derecho en una celda del calendario para pegarla.';

  @override
  String get calendarTaskCopiedPasteInstructionTouch =>
      'Tarea copiada. Mantén pulsada una celda del calendario para pegarla.';

  @override
  String get calendarTaskCopiedClipboard => 'Tarea copiada al portapapeles';

  @override
  String get calendarCopyTask => 'Copiar tarea';

  @override
  String get calendarDeleteTask => 'Eliminar tarea';

  @override
  String get calendarSelectionNoneShort => 'No hay tareas seleccionadas.';

  @override
  String get calendarSelectionMixedRecurrence =>
      'Las tareas tienen configuraciones de recurrencia distintas. Las actualizaciones se aplicarán a todas las seleccionadas.';

  @override
  String get calendarSelectionNoTasksHint =>
      'No hay tareas seleccionadas. Usa la opción Seleccionar en el calendario para elegir tareas que editar.';

  @override
  String get calendarSelectionRemove => 'Quitar de la selección';

  @override
  String get calendarAdvancedLabel => 'Avanzado';

  @override
  String get calendarTaskDetailsSection => 'Detalles';

  @override
  String get calendarTaskSortTooltip => 'Ordenar tareas';

  @override
  String get calendarTaskSortManual => 'Manual';

  @override
  String get calendarTaskOrderSaveFailed =>
      'No se pudo guardar el orden de las tareas.';

  @override
  String get calendarReminderOrderSaveFailed =>
      'No se pudo guardar el orden de los recordatorios.';

  @override
  String get calendarTaskSortDateAdded => 'Fecha de creación';

  @override
  String get calendarTaskSortImportance => 'Importancia';

  @override
  String get calendarUnscheduledTitle => 'Tareas sin programar';

  @override
  String get calendarUnscheduledEmptyLabel => 'No hay tareas sin programar';

  @override
  String get calendarUnscheduledEmptyHint =>
      'Las tareas que agregues aparecerán aquí';

  @override
  String get calendarRemindersTitle => 'Recordatorios';

  @override
  String get calendarRemindersEmptyLabel => 'Aún no hay recordatorios';

  @override
  String get calendarRemindersEmptyHint =>
      'Añade una fecha límite para crear un recordatorio';

  @override
  String get calendarNothingHere => 'Nada aquí todavía';

  @override
  String get calendarTaskNotFound => 'Tarea no encontrada';

  @override
  String get calendarDayEventsTitle => 'Eventos del día';

  @override
  String get calendarDayEventsEmpty => 'No hay eventos de dia para esta fecha';

  @override
  String get calendarMonthEmpty => 'No hay eventos ni reuniones este mes';

  @override
  String get calendarMonthAgendaTitle => 'Reuniones y eventos de día completo';

  @override
  String get calendarMonthAgendaDescription =>
      'Abre la vista diaria para ver las tareas programadas.';

  @override
  String get calendarDayEventsAdd => 'Agregar evento del día';

  @override
  String get accessibilityNewContactLabel => 'Dirección de contacto';

  @override
  String get accessibilityNewContactHint => 'alguien@ejemplo.com';

  @override
  String get accessibilityStartChat => 'Iniciar chat';

  @override
  String get accessibilityStartChatHint =>
      'Envía esta dirección para iniciar una conversación.';

  @override
  String get accessibilityMessagesEmpty => 'Aún no hay mensajes';

  @override
  String get accessibilityMessageNoContent => 'Sin contenido de mensaje';

  @override
  String get accessibilityActionsTitle => 'Acciones';

  @override
  String get accessibilityReadNewMessages => 'Leer mensajes nuevos';

  @override
  String get accessibilityUnreadSummaryDescription =>
      'Céntrate en las conversaciones con mensajes sin leer';

  @override
  String get accessibilityStartNewChat => 'Iniciar un nuevo chat';

  @override
  String get accessibilityStartNewChatDescription =>
      'Elige un contacto o escribe una dirección';

  @override
  String get accessibilityInvitesTitle => 'Invitaciones';

  @override
  String get accessibilityPendingInvites => 'Invitaciones pendientes';

  @override
  String get accessibilityAcceptInvite => 'Aceptar invitación';

  @override
  String get accessibilityInviteAccepted => 'Invitación aceptada';

  @override
  String get accessibilityInviteDismissed => 'Invitación rechazada';

  @override
  String get accessibilityInviteUpdateFailed =>
      'No se pudo actualizar la invitación';

  @override
  String get accessibilityUnreadEmpty => 'No hay conversaciones sin leer';

  @override
  String get accessibilityInvitesEmpty => 'No hay invitaciones pendientes';

  @override
  String get accessibilityMessagesTitle => 'Mensajes';

  @override
  String get accessibilityNoConversationSelected =>
      'No hay conversación seleccionada';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return 'Mensajes con $name';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender a las $timestamp: $body';
  }

  @override
  String get accessibilityMessageSent => 'Mensaje enviado.';

  @override
  String get accessibilityDiscardWarning =>
      'Sal de nuevo para descartar los cambios sin guardar.';

  @override
  String get accessibilityDraftLoaded =>
      'Borrador cargado. Presiona Escape para salir o Guardar para mantener los cambios.';

  @override
  String accessibilityDraftLabel(Object id) {
    return 'Borrador $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return 'Borrador para $recipients';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return 'Nuevo mensaje de $sender a las $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return 'Archivo adjunto: $filename';
  }

  @override
  String get accessibilityAttachmentGeneric => 'Adjunto';

  @override
  String get accessibilityUploadAvailable => 'Carga disponible';

  @override
  String get accessibilityUnknownContact => 'Contacto desconocido';

  @override
  String get accessibilityChooseContact => 'Elegir un contacto';

  @override
  String get accessibilityUnreadConversations => 'Conversaciones sin leer';

  @override
  String get accessibilityStartNewAddress => 'Ingresar una nueva dirección';

  @override
  String accessibilityConversationWith(Object name) {
    return 'Conversación con $name';
  }

  @override
  String get accessibilityConversationLabel => 'Conversación';

  @override
  String get accessibilityDialogLabel => 'Diálogo de accesibilidad';

  @override
  String get accessibilityDialogHint =>
      'Presiona Tab para ver los atajos, usa las flechas dentro de las listas, Mayús más flechas para moverte entre grupos o Escape para salir.';

  @override
  String get accessibilityNoActionsAvailable =>
      'No hay acciones disponibles ahora';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return 'Paso $position de $total: $label. Activa para saltar a este paso.';
  }

  @override
  String get accessibilityShortcutOpenMenu => 'Abrir menú';

  @override
  String get accessibilityShortcutBack => 'Atrás un paso o cerrar';

  @override
  String get accessibilityShortcutNextFocus => 'Siguiente objetivo de foco';

  @override
  String get accessibilityShortcutPreviousFocus => 'Objetivo de foco anterior';

  @override
  String get accessibilityShortcutActivateItem => 'Activar elemento';

  @override
  String get accessibilityShortcutNextItem => 'Elemento siguiente';

  @override
  String get accessibilityShortcutPreviousItem => 'Elemento anterior';

  @override
  String get accessibilityShortcutNextGroup => 'Siguiente grupo';

  @override
  String get accessibilityShortcutPreviousGroup => 'Grupo anterior';

  @override
  String get accessibilityShortcutFirstItem => 'Primer elemento';

  @override
  String get accessibilityShortcutLastItem => 'Último elemento';

  @override
  String get shortcutEnableTitle => '¿Activar atajos de teclado?';

  @override
  String get shortcutEnableDescription =>
      'Activa los atajos en este dispositivo y ejecuta el comando ahora. Puedes cambiarlos en Ajustes.';

  @override
  String get shortcutEnable => 'Activar';

  @override
  String get shortcutKeepOff => 'Mantener desactivados';

  @override
  String get shortcutRestore => 'Restaurar valores predeterminados';

  @override
  String get shortcutUnassigned => 'Sin asignar';

  @override
  String get shortcutRecord => 'Pulsa una combinación. Esc para cancelar.';

  @override
  String get shortcutReserved =>
      'Elige otra combinación con Ctrl o ⌘ y una letra o un número.';

  @override
  String get shortcutDuplicate => 'Este atajo ya está en uso.';

  @override
  String get shortcutNavigation => 'Navegación por teclado';

  @override
  String get shortcutZoomReset => 'Restablecer zoom';

  @override
  String get accessibilityKeyboardShortcutsTitle => 'Atajos de teclado';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return 'Atajo de teclado: $description';
  }

  @override
  String get accessibilityTextFieldHint =>
      'Ingresa texto. Usa Tab para avanzar o Escape para regresar o cerrar el menú.';

  @override
  String get accessibilityLoadingLabel => 'Cargando';

  @override
  String get accessibilityComposerPlaceholder => 'Escribe un mensaje';

  @override
  String accessibilityRecipientLabel(Object name) {
    return 'Destinatario $name';
  }

  @override
  String get accessibilityRecipientRemoveHint =>
      'Presiona retroceso o suprimir para quitar';

  @override
  String get accessibilityMessageActionsLabel => 'Acciones del mensaje';

  @override
  String get accessibilityMessageActionsHint =>
      'Guardar como borrador o enviar este mensaje';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return 'Mensaje $position de $total';
  }

  @override
  String get accessibilityNoMessages => 'No hay mensajes';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return 'De $sender a las $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return 'De $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      'Usa las flechas para moverte entre mensajes. Mayús más flechas cambia de grupo. Presiona Escape para salir.';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return 'Sección $section con $count elementos';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return 'Lista de acciones con $count elementos';
  }

  @override
  String get accessibilityActionListHint =>
      'Usa flechas para moverte, Mayús más flechas para cambiar de grupo, Inicio/Fin para saltar, Enter para activar, Escape para salir.';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return 'Elemento $position de $total en $section';
  }

  @override
  String get accessibilityActionReadOnlyHint =>
      'Usa las flechas para recorrer la lista';

  @override
  String get accessibilityActionActivateHint => 'Presiona Enter para activar';

  @override
  String get accessibilityDismissHighlight => 'Descartar destacado';

  @override
  String get accessibilityNeedsAttention => 'Requiere atención';

  @override
  String get profileJumpToTop => 'Volver arriba';

  @override
  String get settingsWebsiteLabel => 'Sitio web';

  @override
  String get settingsDonateLabel => 'Donar';

  @override
  String get settingsSupportAxichat => 'Apoyar a Axichat';

  @override
  String get settingsDonationDescription =>
      'Las donaciones ayudan a mantener Axichat y sus servidores.';

  @override
  String get settingsDonationDonated => 'Ya he donado';

  @override
  String get settingsDonationThanks => '¡Gracias por apoyar a Axichat!';

  @override
  String get settingsDonationHidden =>
      'Puedes donar más adelante desde la web de Axichat o en Ajustes → Acerca de → Donar.';

  @override
  String get profileFeedbackPromptTitle => 'Ayúdanos a mejorar Axichat';

  @override
  String get profileFeedbackReadAll => 'Leemos todos los comentarios.';

  @override
  String get profileFeedbackIssueQuestion =>
      '¿Hay algo molesto o que no funcione en Axichat?';

  @override
  String get profileFeedbackFeatureQuestion =>
      '¿Hay alguna función que te gustaría que añadamos?';

  @override
  String get profileFeedbackAction => 'Comentarios';

  @override
  String get profileFeedbackAlreadyResponded => 'Ya respondí';

  @override
  String get profileFeedbackHide => 'Ocultar';

  @override
  String get profileFeedbackDontAskAgain => 'No volver a preguntar';

  @override
  String get profileFeedbackAnswerPlaceholder => 'Escribe tus comentarios';

  @override
  String get profileFeedbackAnswerRequired =>
      'Responde al menos una pregunta antes de enviar.';

  @override
  String get profileFeedbackEmailSubject => 'Comentarios sobre Axichat';

  @override
  String get profileFeedbackThankYou =>
      '¡Gracias por ayudarnos a mejorar Axichat!';

  @override
  String get profileFeedbackSendFailed =>
      'No se pudieron enviar los comentarios.';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      'Este es tu Jabber ID. Consta de tu nombre de usuario y dominio; es una dirección única que te representa en la red XMPP.';

  @override
  String get profileResourceDescription =>
      'Este es tu recurso XMPP. Cada dispositivo que usas tiene uno diferente, por eso tu teléfono puede tener un estado distinto al de tu computadora.';

  @override
  String get profileStatusPlaceholder => 'Mensaje de estado';

  @override
  String get profileArchives => 'Ver archivos';

  @override
  String get profileEditAvatar => 'Editar avatar';

  @override
  String get profileLinkedEmailAccounts => 'Cuentas de correo';

  @override
  String get externalEmailAccountsTitle => 'Cuentas de correo conectadas';

  @override
  String get externalEmailAccountsDescription =>
      'Lee y gestiona tu correo actual en Axichat.';

  @override
  String get externalEmailAccountsDeviceNotice =>
      'Conecta cada cuenta por separado en cada dispositivo que uses.';

  @override
  String get externalEmailAccountsEmpty =>
      'No hay cuentas de correo externas conectadas en este dispositivo.';

  @override
  String get externalEmailAccountAdd => 'Conectar cuenta de correo';

  @override
  String get externalEmailAccountUpdatePassword => 'Editar ajustes de cuenta';

  @override
  String get externalEmailAccountAddressLabel =>
      'Dirección de correo electrónico';

  @override
  String get externalEmailAccountAppPasswordLabel => 'Contraseña de aplicación';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      'Crea una contraseña de aplicación en los ajustes de seguridad de tu proveedor de correo. Es posible que la contraseña habitual de tu cuenta no funcione.';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      'Para Gmail, activa la verificación en dos pasos y crea una contraseña de aplicación de 16 caracteres para Axichat en los ajustes de seguridad de tu cuenta de Google.';

  @override
  String get externalEmailAccountStatusConnected => 'Conectada';

  @override
  String get externalEmailAccountStatusAuthenticationRequired =>
      'Inicio de sesión necesario';

  @override
  String get externalEmailAccountRemoveTitle =>
      '¿Quitar la cuenta de correo de este dispositivo?';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat dejará de conectarse a $account en este dispositivo. El correo ya importado en Axichat permanecerá en tu historial local. El buzón del proveedor y las conexiones en tus otros dispositivos no cambiarán.';
  }

  @override
  String get externalEmailAccountInvalidAddress =>
      'Introduce una dirección de correo electrónico válida.';

  @override
  String get externalEmailAccountMissingPassword =>
      'Introduce la contraseña que exige tu proveedor.';

  @override
  String get externalEmailAccountDuplicate =>
      'Esa cuenta de correo ya está conectada en este dispositivo.';

  @override
  String get externalEmailAccountPrincipalAddress =>
      'Conecta una cuenta distinta de tu cuenta principal de Axichat.';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      'El proveedor rechazó el inicio de sesión. Comprueba el usuario, la contraseña y las instrucciones del proveedor.';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat no ha podido configurar esa cuenta de correo. Revisa los ajustes del proveedor e inténtalo de nuevo.';

  @override
  String get externalEmailAccountUnavailable =>
      'La conexión de cuentas de correo externas no está disponible actualmente.';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return 'Recibido en $mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return 'Recibido en $mailbox · Respondiendo desde $sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return 'Recibido a través de $mailbox';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      'El envío desde este buzón no está disponible en este momento. Puedes usar tu cuenta principal en otro chat.';

  @override
  String get chatExternalMailboxUpgrade => 'Mejorar el plan';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return 'Solo mensajes enviados · Conecta $mailbox en este dispositivo para recibir correo entrante y acceder al historial.';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return 'El correo recibido en $mailbox es de solo lectura con este plan.';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return 'Responder desde $principal';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return 'Vuelve a conectar $sender para enviar este borrador o cambia a $principal.';
  }

  @override
  String get profileBlocklistTitle => 'Lista de bloqueo';

  @override
  String get profileChangePassword => 'Cambiar contraseña';

  @override
  String get profileDeleteAccount => 'Eliminar cuenta';

  @override
  String profileExportActionLabel(Object label) {
    return 'Exportar $label';
  }

  @override
  String get profileExportXmppMessagesLabel => 'Mensajes XMPP';

  @override
  String get profileExportXmppContactsLabel => 'Contactos XMPP';

  @override
  String get profileExportEmailMessagesLabel => 'Correos (.eml)';

  @override
  String get profileExportEmailContactsLabel => 'Contactos de correo';

  @override
  String profileExportShareText(Object label) {
    return 'Exportación de Axichat: $label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Exportación de Axichat: $label';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return 'Exportación de $label guardada.';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return 'No hay $label para exportar.';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return 'No se pudo exportar $label.';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return 'La exportación de $label es demasiado grande para guardarla en este dispositivo.';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return 'Exportación de $label guardada con advertencias. Parte del contenido del correo o de los archivos adjuntos no se incluyó; consulta warnings.txt en el ZIP.';
  }

  @override
  String get profileMessageExportWarningTitle => 'Exportar mensajes';

  @override
  String get profileMessageExportWarningMessage =>
      'Las exportaciones de mensajes no están cifradas y otras apps o servicios en la nube pueden leerlas.';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return 'Compartir no está disponible en esta plataforma. Exportación de $label guardada en $path.';
  }

  @override
  String get profileExportCopyPathAction => 'Copiar ruta';

  @override
  String get profileExportPathCopiedMessage =>
      'Ruta de exportación copiada al portapapeles.';

  @override
  String get profileExportFormatTitle => 'Elegir formato de exportación';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle =>
      'Funciona con la mayoría de libretas de direcciones.';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle =>
      'Tarjetas de contacto estándar.';

  @override
  String get profileExportCsvHeaderName => 'Nombre';

  @override
  String get profileExportCsvHeaderAddress => 'Dirección';

  @override
  String get profileExportContactsFilenameFallback => 'contactos';

  @override
  String get termsAcceptLabel => 'Acepto los términos y condiciones';

  @override
  String get termsAgreementPrefix => 'Aceptas nuestras ';

  @override
  String get termsAgreementTerms => 'términos';

  @override
  String get termsAgreementAnd => ' y ';

  @override
  String get termsAgreementPrivacy => 'privacidad';

  @override
  String get termsAgreementError => 'Debes aceptar los términos y condiciones';

  @override
  String get commonContinue => 'Continuar';

  @override
  String get commonDelete => 'Eliminar';

  @override
  String get commonSave => 'Guardar';

  @override
  String get commonRetry => 'Reintentar';

  @override
  String get commonRemove => 'Quitar';

  @override
  String get commonSend => 'Enviar';

  @override
  String get commonDismiss => 'Descartar';

  @override
  String get settingsButtonLabel => 'Configuración';

  @override
  String get settingsSectionAccount => 'Cuenta';

  @override
  String get settingsSectionData => 'Datos';

  @override
  String get settingsSectionImportant => 'Importante';

  @override
  String get settingsSectionAppearance => 'Apariencia';

  @override
  String get settingsSectionNotifications => 'Notificaciones';

  @override
  String get settingsSectionSecurity => 'Seguridad';

  @override
  String get settingsSyncStatusNotSynced => 'No sincronizado';

  @override
  String get settingsSaveStatusNotSaved => 'No guardado';

  @override
  String get settingsSyncStatusDeviceOnly => 'Solo este dispositivo';

  @override
  String get settingsSyncStatusSyncing => 'Sincronizando';

  @override
  String settingsOverridesList(Object chats) {
    return 'Chats con un ajuste diferente: $chats';
  }

  @override
  String get settingsOverridesResetAll => 'Restablecer excepciones de chats';

  @override
  String get settingsSyncFailureMessage =>
      'El ajuste se guardó localmente, pero falló la sincronización.';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsThemeMode => 'Modo de tema';

  @override
  String get settingsThemeModeSystem => 'Sistema';

  @override
  String get settingsThemeModeLight => 'Claro';

  @override
  String get settingsThemeModeDark => 'Oscuro';

  @override
  String get settingsColorScheme => 'Esquema de color';

  @override
  String get settingsAppIcon => 'Icono de la aplicación';

  @override
  String get settingsAppIconWhiteOnBlack => 'Blanco sobre negro';

  @override
  String get settingsAppIconBlackOnWhite => 'Negro sobre blanco';

  @override
  String get settingsAppIconChangeFailure =>
      'No se pudo cambiar el icono de la aplicación.';

  @override
  String get settingsMessageAlignment => 'Alineación de mensajes';

  @override
  String get settingsMessageAlignmentAlternating => 'Izquierda y derecha';

  @override
  String get settingsMessageAlignmentLeft => 'Todos a la izquierda';

  @override
  String get settingsMessageTextSize => 'Tamaño del texto de los mensajes';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => 'Avatares coloridos';

  @override
  String get settingsColorfulAvatarsDescription =>
      'Genera colores de fondo diferentes para cada avatar.';

  @override
  String get settingsLowMotion => 'Reducir movimiento';

  @override
  String get settingsLowMotionDescription =>
      'Pausa las animaciones decorativas y respeta el ajuste del sistema.';

  @override
  String get settingsSyncNotices =>
      'Indicadores de progreso abajo a la izquierda';

  @override
  String get settingsSyncNoticesDescription =>
      'Estado de la sincronización en segundo plano. Los avisos de cifrado y acciones siguen visibles.';

  @override
  String get settingsSyncNoticesAll => 'Mostrar todos';

  @override
  String get settingsSyncNoticesErrors => 'Solo errores';

  @override
  String get settingsSyncNoticesHidden => 'Ocultar todos';

  @override
  String get settingsSectionChats => 'Preferencias de chat';

  @override
  String get settingsSectionEmail => 'Preferencias de correo';

  @override
  String get settingsSectionAbout => 'Acerca de';

  @override
  String get settingsAboutAxichat => 'Acerca de Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\nEste programa es software libre: puedes redistribuirlo y/o modificarlo bajo los términos de la Licencia Pública General Affero de GNU publicada por la Free Software Foundation, ya sea la versión 3 de la Licencia o (a tu elección) cualquier versión posterior.\n\nEste programa se distribuye con la esperanza de que sea útil, pero SIN NINGUNA GARANTÍA; incluso sin la garantía implícita de COMERCIABILIDAD o IDONEIDAD PARA UN PROPÓSITO PARTICULAR. Consulta la Licencia Pública General Affero de GNU para más detalles.\n\nDeberías haber recibido una copia de la Licencia Pública General Affero de GNU junto con este programa. Si no, consulta <https://www.gnu.org/licenses/>.';

  @override
  String get settingsTermsLabel => 'Términos';

  @override
  String get settingsPrivacyLabel => 'Privacidad';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications =>
      'Silenciar todas las notificaciones';

  @override
  String get settingsMuteAllNotificationsDescription =>
      'Desactiva las notificaciones de chat y correo en este dispositivo.';

  @override
  String get settingsMuteChatNotifications =>
      'Silenciar notificaciones de chat';

  @override
  String get settingsMuteChatNotificationsDescription =>
      'Deja de recibir notificaciones de mensajes de chat en este dispositivo.';

  @override
  String get settingsMuteEmailNotifications =>
      'Silenciar notificaciones de correo';

  @override
  String get settingsMuteEmailNotificationsDescription =>
      'Deja de recibir notificaciones de mensajes de correo en este dispositivo.';

  @override
  String get settingsMuteNotifications => 'Silenciar notificaciones';

  @override
  String get settingsMuteNotificationsDescription =>
      'Deja de recibir notificaciones de mensajes.';

  @override
  String get settingsNotificationPreviews =>
      'Previsualizaciones de notificación';

  @override
  String get settingsNotificationPreviewsDescription =>
      'Mostrar el contenido de los mensajes en notificaciones y en la pantalla de bloqueo.';

  @override
  String get settingsChatReadReceipts =>
      'Enviar confirmaciones de lectura de chats';

  @override
  String get settingsChatReadReceiptsDescription =>
      'Si está activado, abrir un chat mientras la app está activa envía confirmaciones de lectura para los mensajes visibles.';

  @override
  String get settingsChatSendOnEnter => 'Enviar chats con Enter';

  @override
  String get settingsChatSendOnEnterDescription =>
      'Si está activado, Enter envía mensajes de chat. Mayús+Enter inserta una línea nueva.';

  @override
  String get settingsEmailReadReceipts =>
      'Enviar confirmaciones de lectura de correo';

  @override
  String get settingsEmailReadReceiptsDescription =>
      'Si está activado, abrir un chat de correo mientras la app está activa envía confirmaciones de lectura (MDN) para los mensajes visibles.';

  @override
  String get settingsEmailSenderDisplayName => 'Nombre del remitente';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      'El nombre que los destinatarios pueden ver en el campo De. Esto no cambia tu dirección de correo.';

  @override
  String get externalEmailSenderNameDefaultHint =>
      'Déjalo en blanco para enviar solo con tu dirección de correo electrónico.';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return 'Nombre de remitente guardado: $displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => 'Solo la dirección de correo';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return 'Preferido: $displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => 'Editar';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle =>
      'Nombre del remitente';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      'Elige el nombre del remitente que se usará en los correos salientes.';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => 'Nombre completo';

  @override
  String get settingsEmailSenderDisplayNameReset =>
      'Usar el valor predeterminado de la dirección';

  @override
  String get settingsEmailSenderDisplayNameInvalid =>
      'Introduce un nombre de remitente.';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return 'El nombre del remitente no debe superar $max $unit.';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure =>
      'No se pudo actualizar el nombre del remitente. Inténtalo de nuevo.';

  @override
  String get settingsEmailSenderDisplayNameReadFailure =>
      'No se pudo cargar el nombre de remitente guardado.';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      'No se pudo confirmar el guardado. Actualiza para comprobar el nombre guardado.';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => 'No aplicado';

  @override
  String get settingsEmailSendOnEnter => 'Enviar correos con Enter';

  @override
  String get settingsEmailSendOnEnterDescription =>
      'Si está activado, Enter envía mensajes de correo. Mayús+Enter inserta una línea nueva.';

  @override
  String get settingsEmailSendConfirmation =>
      'Confirmar antes de enviar correos';

  @override
  String get settingsEmailSendConfirmationDescription =>
      'Muestra una revisión con destinatarios y cuerpo antes de enviar cada correo.';

  @override
  String get settingsEmailComposerWatermark => 'Añadir «Sent from Axichat»';

  @override
  String get settingsEmailComposerWatermarkDescription =>
      'Empieza los nuevos correos con un texto que puedes editar o eliminar.';

  @override
  String get settingsTypingIndicators => 'Enviar indicadores de escritura';

  @override
  String get settingsTypingIndicatorsDescription =>
      'Permite que otros en el chat vean cuando estás escribiendo.';

  @override
  String get authCustomServerTitle => 'Servidor personalizado';

  @override
  String get authCustomServerDescription =>
      'Elige el dominio de la cuenta. Déjalo vacío para usar axi.im. Para un servidor personalizado, introduce su dominio; los pasos de configuración están en https://github.com/axichat/selfhost.';

  @override
  String get authCustomServerSignupDescription =>
      'Introduce el dominio del servidor personalizado en el que quieres registrarte. Los servidores personalizados deben configurarse con https://github.com/axichat/selfhost antes de que esta app pueda crear cuentas en ellos.';

  @override
  String get authCustomServerLinkAccounts =>
      'Para usar una cuenta de chat o correo existente, inicia sesión en Axichat. Abre Ajustes → Cuenta y elige Conectar cuentas de chat existentes o Conectar cuentas de correo existentes.';

  @override
  String get authCustomServerDomainOrIp => 'Dominio';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => 'Usar DNS';

  @override
  String get authCustomServerUseSrv => 'Usar SRV';

  @override
  String get authCustomServerRequireDnssec => 'Requerir DNSSEC';

  @override
  String get authCustomServerXmppHostPlaceholder => 'Host XMPP (opcional)';

  @override
  String get authCustomServerPortPlaceholder => 'Puerto';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'Host SMTP (opcional)';

  @override
  String get authCustomServerImapHostPlaceholder => 'Host IMAP (opcional)';

  @override
  String get authCustomServerApiPortPlaceholder => 'Puerto API';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      'URL de aprovisionamiento de correo (opcional)';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder =>
      'Token público de correo (opcional)';

  @override
  String get authCustomServerReset => 'Restablecer a axi.im';

  @override
  String get authCustomServerOpenSettings =>
      'Abrir ajustes de servidor personalizado';

  @override
  String get authCustomServerAdvancedHint =>
      'Las opciones avanzadas del servidor se mantienen ocultas hasta que toques el sufijo de usuario.';

  @override
  String get authUnregisterTitle => 'Dar de baja';

  @override
  String get authUnregisterConfirmTitle => '¿Eliminar cuenta?';

  @override
  String get authUnregisterConfirmMessage =>
      'Esto eliminará permanentemente tu cuenta y los datos locales. Esta acción no se puede deshacer.';

  @override
  String get authUnregisterConfirmAction => 'Eliminar cuenta';

  @override
  String get authUnregisterProgressLabel =>
      'Esperando la eliminación de la cuenta';

  @override
  String get authPasswordPlaceholder => 'Contraseña';

  @override
  String get authPasswordCurrentPlaceholder => 'Contraseña anterior';

  @override
  String get authPasswordNewPlaceholder => 'Nueva contraseña';

  @override
  String get authPasswordConfirmNewPlaceholder => 'Confirmar nueva contraseña';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      'Esta cuenta usa una contraseña gestionada por el dispositivo. La contraseña actual no es necesaria en este dispositivo.';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      'Esta cuenta usa una contraseña gestionada por el dispositivo. Axichat la usará automáticamente para confirmar la eliminación.';

  @override
  String get authChangePasswordProgressLabel =>
      'Esperando el cambio de contraseña';

  @override
  String get authLogoutTitle => 'Cerrar sesión';

  @override
  String get authLogoutNormal => 'Cerrar sesión';

  @override
  String get authLogoutNormalDescription => 'Cerrar sesión de esta cuenta.';

  @override
  String get authLogoutInProgressDescription =>
      'Terminando el cierre de sesión. Espera.';

  @override
  String get authLogoutBurn => 'Borrar cuenta';

  @override
  String get authLogoutBurnDescription =>
      'Cerrar sesión y borrar los datos locales de esta cuenta.';

  @override
  String get chatAttachmentBlockedTitle => 'Adjunto bloqueado';

  @override
  String get chatEmailImageBlockedLabel => 'Imágenes bloqueadas';

  @override
  String get chatEmailImageFailedLabel => 'Imagen fallida';

  @override
  String get chatEmailLoadImagesButton => 'Cargar imágenes';

  @override
  String get chatEmailInteractiveContentBlockedLabel =>
      'Contenido interactivo bloqueado por seguridad';

  @override
  String get chatEmailUnblockInteractiveContentButton => 'Desbloquear';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return 'El $timestamp, $sender escribió:';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender escribió:';
  }

  @override
  String get chatEmailExpandQuoted => 'Expandir texto citado';

  @override
  String get chatEmailCollapseQuoted => 'Contraer texto citado';

  @override
  String get chatEmailViewOriginalButton => 'Ver original';

  @override
  String get chatEmailViewingOriginalButton => 'Viendo original';

  @override
  String get chatEmailOriginalContentConfirmTitle => '¿Ver correo original?';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      'Ver el correo original usa el HTML sin procesar del remitente. Axichat sigue bloqueando scripts y las imágenes remotas respetan tu ajuste de imágenes, pero los enlaces y el contenido remoto pueden exponer seguimiento o destinos no seguros.';

  @override
  String get chatEmailInlineImagesUnsupportedLabel =>
      'Algunas imágenes insertadas del correo no se pueden mostrar.';

  @override
  String get chatAttachmentBlockedDescription =>
      'Cargar adjuntos de contactos desconocidos solo si confías en ellos. Lo descargaremos cuando lo apruebes.';

  @override
  String get chatAttachmentLoad => 'Cargar adjunto';

  @override
  String get chatAttachmentUnavailable => 'Adjunto no disponible';

  @override
  String get chatAttachmentSendFailed => 'No se pudo enviar el adjunto.';

  @override
  String get chatAttachmentRetryUpload => 'Reintentar carga';

  @override
  String get chatAttachmentRemoveAttachment => 'Quitar adjunto';

  @override
  String get chatAttachmentStatusUploading => 'Subiendo adjunto…';

  @override
  String get chatAttachmentStatusQueued => 'Esperando para enviar';

  @override
  String get chatAttachmentStatusFailed => 'Carga fallida';

  @override
  String get chatAttachmentLoading => 'Cargando adjunto';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return 'Cargando $percent';
  }

  @override
  String get chatAttachmentDownload => 'Descargar adjunto';

  @override
  String get commonDownload => 'Descargar';

  @override
  String get chatAttachmentPreview => 'Previsualizar';

  @override
  String get attachmentPreviewUnavailable =>
      'No hay vista previa disponible para este archivo.';

  @override
  String get chatAttachmentDownloadAndPreview => 'Descargar y previsualizar';

  @override
  String get chatAttachmentDownloadAndOpen => 'Descargar y abrir';

  @override
  String get chatAttachmentDownloadAndSave => 'Descargar y guardar';

  @override
  String get chatAttachmentDownloadAndShare => 'Descargar y compartir';

  @override
  String get chatAttachmentExportTitle => '¿Guardar adjunto?';

  @override
  String get chatAttachmentExportMessage =>
      'Esto copiará el adjunto al almacenamiento compartido. Las exportaciones no están cifradas y otras apps pueden leerlas. ¿Continuar?';

  @override
  String get chatAttachmentExportConfirm => 'Guardar';

  @override
  String get chatAttachmentExportCancel => 'Cancelar';

  @override
  String get chatMediaMetadataWarningTitle =>
      'Los medios pueden incluir metadatos';

  @override
  String get chatMediaMetadataWarningMessage =>
      'Las fotos y los videos pueden incluir ubicación y datos del dispositivo. ¿Continuar?';

  @override
  String get chatNotificationPreviewOptionInherit =>
      'Usar la configuración de la app';

  @override
  String get chatNotificationPreviewOptionShow =>
      'Mostrar vistas previas siempre';

  @override
  String get chatNotificationPreviewOptionHide =>
      'Ocultar vistas previas siempre';

  @override
  String get chatNotificationBehaviorOptionInherit => 'Heredar global';

  @override
  String get chatNotificationBehaviorOptionMute => 'Silenciar este chat';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify =>
      'Notificar siempre este chat';

  @override
  String chatSettingInheritOption(Object value) {
    return 'Heredar ($value)';
  }

  @override
  String get chatSettingStateOn => 'Activado';

  @override
  String get chatSettingStateOff => 'Desactivado';

  @override
  String get chatAttachmentUnavailableDevice =>
      'El adjunto ya no está disponible en este dispositivo';

  @override
  String get chatAttachmentInvalidLink => 'Enlace de adjunto no válido';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return 'No se pudo abrir $target';
  }

  @override
  String get chatAttachmentTypeMismatchTitle => 'Tipo de adjunto no coincide';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return 'Este adjunto indica que es $declared, pero el archivo parece $detected. Abrirlo podría ser inseguro. ¿Continuar?';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => 'Abrir de todos modos';

  @override
  String get chatAttachmentHighRiskTitle => 'Archivo potencialmente inseguro';

  @override
  String get chatAttachmentHighRiskMessage =>
      'Este tipo de archivo puede ser peligroso al abrirlo. Recomendamos guardarlo y escanearlo antes de abrirlo. ¿Continuar?';

  @override
  String get chatAttachmentUnknownSize => 'Tamaño desconocido';

  @override
  String get chatAttachmentOnThisDevice => 'En este dispositivo';

  @override
  String get chatAttachmentNotDownloadedYet => 'Aún no descargado';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message (archivo: $fileName)';
  }

  @override
  String get chatAttachmentMenuHint => 'Abre el menú para ver acciones.';

  @override
  String get accessibilityActionsLabel => 'Acciones de accesibilidad';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return 'Acciones de accesibilidad ($shortcut)';
  }

  @override
  String get shorebirdUpdateAvailable =>
      'Actualización disponible: cierra sesión y reinicia la app';

  @override
  String get updatePromptTitle => 'Actualización disponible';

  @override
  String get updatePromptStoreMessage =>
      'Hay una versión más reciente de Axichat disponible. Actualiza ahora para instalar la última versión.';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'La versión $version de Axichat está disponible. Actualiza ahora para instalar la última versión.';
  }

  @override
  String get updatePromptPatchReadyTitle => 'Parche listo';

  @override
  String get updatePromptPatchReadyMessage =>
      'El último parche de Axichat está listo. Reinicia la app para aplicarlo.';

  @override
  String get updateStatusStoreAvailable => 'Actualización disponible';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return 'Actualización disponible: v$version';
  }

  @override
  String get updateStatusPatchReady =>
      'Parche listo: reinicia la app para aplicarlo';

  @override
  String get updateStatusInProgress => 'Actualización en curso.';

  @override
  String get updateActionShowStatus => 'Mostrar estado de la actualización';

  @override
  String get updateActionUpdate => 'Actualizar';

  @override
  String get updateActionLater => 'Más tarde';

  @override
  String get updateActionOk => 'Aceptar';

  @override
  String get updateActionFailed => 'No se pudo iniciar la actualización.';

  @override
  String get updateActionOpenFailed =>
      'No se pudo abrir la página de actualización.';

  @override
  String get updateActionDeclined => 'La actualización fue rechazada.';

  @override
  String get calendarEditTaskTitle => 'Editar tarea';

  @override
  String get calendarEditUnsavedChangesTitle => 'Cambios sin guardar';

  @override
  String get calendarEditUnsavedChangesMessage =>
      '¿Guardar cambios antes de cerrar esta tarea?';

  @override
  String get calendarEditDiscardChanges => 'Descartar';

  @override
  String get calendarDateTimeLabel => 'Fecha y hora';

  @override
  String get calendarSelectDate => 'Seleccionar fecha';

  @override
  String get calendarSelectTime => 'Seleccionar hora';

  @override
  String get calendarDurationLabel => 'Duración';

  @override
  String get calendarSelectDuration => 'Seleccionar duración';

  @override
  String get calendarCriticalPathRepeatConflict =>
      'Las tareas de una ruta crítica no se pueden repetir. Desactiva la repetición o quita la tarea de todas las rutas activas.';

  @override
  String get calendarAddToCriticalPath => 'Agregar a la ruta crítica';

  @override
  String get calendarNoCriticalPathMembership =>
      'No está en ninguna ruta crítica';

  @override
  String get calendarGuestTitle => 'Calendario de invitado';

  @override
  String get calendarGuestBanner => 'Modo invitado - Sin sincronización';

  @override
  String get calendarGuestModeLabel => 'Modo invitado';

  @override
  String get calendarGuestModeDescription =>
      'Inicia sesión para sincronizar tareas y activar recordatorios.';

  @override
  String get calendarNoTasksForDate => 'No hay tareas para esta fecha';

  @override
  String get calendarTapToCreateTask => 'Toca + para crear una nueva tarea';

  @override
  String get calendarQuickStats => 'Estadísticas rápidas';

  @override
  String get calendarDueReminders => 'Recordatorios vencidos';

  @override
  String get calendarNextTaskLabel => 'Próxima tarea';

  @override
  String get calendarNone => 'Ninguna';

  @override
  String get calendarViewLabel => 'Vista';

  @override
  String get calendarViewDay => 'Día';

  @override
  String get calendarBackToDayView => 'Volver a la vista diaria';

  @override
  String get calendarViewWeek => 'Semana';

  @override
  String get calendarViewMonth => 'Mes';

  @override
  String get calendarPreviousDate => 'Fecha anterior';

  @override
  String get calendarNextDate => 'Fecha siguiente';

  @override
  String calendarPreviousUnit(Object unit) {
    return 'Anterior $unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return 'Siguiente $unit';
  }

  @override
  String get calendarToday => 'Hoy';

  @override
  String get calendarUndo => 'Deshacer';

  @override
  String get calendarRedo => 'Rehacer';

  @override
  String get calendarOpeningCreator => 'Abriendo creador de tareas...';

  @override
  String calendarWeekOf(Object date) {
    return 'Semana de $date';
  }

  @override
  String get calendarStatusCompleted => 'Completada';

  @override
  String get calendarStatusOverdue => 'Atrasada';

  @override
  String get calendarStatusDueSoon => 'Próxima a vencer';

  @override
  String get calendarStatusPending => 'Pendiente';

  @override
  String get calendarTaskCompletedMessage => '¡Tarea completada!';

  @override
  String get calendarTaskUpdatedMessage => 'Tarea actualizada';

  @override
  String get calendarErrorTitle => 'Se produjo un error';

  @override
  String get calendarErrorTaskNotFound => 'Tarea no encontrada';

  @override
  String get calendarErrorTitleEmpty => 'El título no puede estar vacío';

  @override
  String get calendarErrorTitleTooLong => 'Título demasiado largo';

  @override
  String get calendarErrorDescriptionTooLong => 'Descripción demasiado larga';

  @override
  String get calendarErrorInputInvalid => 'Entrada no válida';

  @override
  String get calendarErrorAddFailed => 'No se pudo agregar la tarea';

  @override
  String get calendarErrorUpdateFailed => 'No se pudo actualizar la tarea';

  @override
  String get calendarErrorDeleteFailed => 'No se pudo eliminar la tarea';

  @override
  String get calendarErrorNetwork => 'Error de red';

  @override
  String get calendarErrorStorage => 'Error de almacenamiento';

  @override
  String get calendarErrorUnknown => 'Error desconocido';

  @override
  String get commonConfirm => 'Confirmar';

  @override
  String get commonOpen => 'Abrir';

  @override
  String get commonSelect => 'Seleccionar';

  @override
  String get commonExport => 'Exportar';

  @override
  String get commonFavorite => 'Favorito';

  @override
  String get commonUnfavorite => 'Quitar favorito';

  @override
  String get commonArchive => 'Archivar';

  @override
  String get commonUnarchive => 'Desarchivar';

  @override
  String get commonShow => 'Mostrar';

  @override
  String get chatMessageViewHtmlAction => 'Mostrar HTML';

  @override
  String get chatMessageShowTextAction => 'Mostrar texto';

  @override
  String get commonHide => 'Ocultar';

  @override
  String get blocklistBlockUser => 'Bloquear usuario';

  @override
  String get blocklistWaitingForUnblock => 'Esperando desbloqueo';

  @override
  String get blocklistUnblockAll => 'Desbloquear todo';

  @override
  String get blocklistUnblock => 'Desbloquear';

  @override
  String get blocklistBlock => 'Bloquear';

  @override
  String get blocklistAddTooltip => 'Agregar a la lista bloqueada';

  @override
  String get blocklistInvalidJid => 'Introduce una dirección válida.';

  @override
  String get blocklistBlockedStatus => 'Bloqueado';

  @override
  String blocklistBlockFailed(Object address) {
    return 'Error al bloquear $address. Inténtalo de nuevo más tarde.';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return 'Error al bloquear $count direcciones. Inténtalo de nuevo más tarde.';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return 'Error al desbloquear $address. Inténtalo de nuevo más tarde.';
  }

  @override
  String blocklistBlocked(Object address) {
    return '$address bloqueado.';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return '$count direcciones bloqueadas.';
  }

  @override
  String blocklistUnblocked(Object address) {
    return '$address desbloqueado.';
  }

  @override
  String get blocklistChangeUnconfirmed =>
      'No se pudo confirmar el cambio. Revisa la lista de bloqueos cuando esta cuenta vuelva a conectarse.';

  @override
  String get blocklistBlockingUnsupported =>
      'El servidor no admite el bloqueo.';

  @override
  String get blocklistUnblockingUnsupported =>
      'El servidor no admite el desbloqueo.';

  @override
  String get blocklistUnblockAllFailed =>
      'No se pudieron desbloquear los usuarios. Inténtalo de nuevo más tarde.';

  @override
  String get blocklistUnblockAllSuccess => 'Todos desbloqueados.';

  @override
  String get mucChangeNickname => 'Cambiar apodo';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return 'Cambiar apodo (actual: $current)';
  }

  @override
  String get mucLeaveRoom => 'Salir de la sala';

  @override
  String get mucLeaveRoomConfirmTitle => '¿Salir de la sala?';

  @override
  String get mucLeaveRoomConfirmBody =>
      'Saldrás de esta sala y se cerrará localmente hasta que vuelvas a unirte.';

  @override
  String get mucDestroyRoom => 'Eliminar sala';

  @override
  String get mucDestroyRoomConfirmTitle => '¿Eliminar sala?';

  @override
  String get mucDestroyRoomConfirmBody =>
      'Esto elimina la sala para todos los miembros, incluidos los que están desconectados.';

  @override
  String get mucNoMembers => 'Aún no hay miembros';

  @override
  String get mucInviteUsers => 'Invitar usuarios';

  @override
  String get mucSendInvites => 'Enviar invitaciones';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      'Solo los contactos XMPP 1:1 del dominio de tu cuenta pueden ser invitados a salas.';

  @override
  String get mucChangeNicknameTitle => 'Cambiar apodo';

  @override
  String get mucEnterNicknamePlaceholder => 'Introduce un apodo';

  @override
  String get mucUpdateNickname => 'Actualizar';

  @override
  String get mucMembersTitle => 'Miembros';

  @override
  String get mucMemberListMayBeIncomplete =>
      'Esta lista puede estar incompleta. Algunos miembros de la sala pueden estar ocultos por el servidor o por tu rol en la sala.';

  @override
  String get mucEditAvatar => 'Editar avatar de la sala';

  @override
  String get mucAvatarMenuDescription =>
      'Los miembros de la sala verán este avatar.';

  @override
  String get mucInviteUser => 'Invitar usuario';

  @override
  String get mucSectionOwners => 'Propietarios';

  @override
  String get mucSectionAdmins => 'Administradores';

  @override
  String get mucSectionModerators => 'Moderadores';

  @override
  String get mucSectionMembers => 'Miembros';

  @override
  String get mucSectionParticipants => 'Participantes';

  @override
  String get mucSectionVisitors => 'Visitantes';

  @override
  String get mucRoleOwner => 'Propietario';

  @override
  String get mucRoleAdmin => 'Administrador';

  @override
  String get mucRoleMember => 'Miembro';

  @override
  String get mucRoleParticipant => 'Participante';

  @override
  String get mucRoleVisitor => 'Visitante';

  @override
  String get mucRoleModerator => 'Moderador';

  @override
  String get mucActionOpenChat => 'Abrir chat';

  @override
  String get mucActionKick => 'Expulsar';

  @override
  String get mucActionBan => 'Bloquear';

  @override
  String get mucActionMakeMember => 'Convertir en miembro';

  @override
  String get mucActionMakeAdmin => 'Hacer administrador';

  @override
  String get mucActionMakeOwner => 'Hacer propietario';

  @override
  String get mucActionGrantModerator => 'Conceder moderador';

  @override
  String get mucActionRevokeModerator => 'Revocar moderador';

  @override
  String get chatsEmptyList => 'Aún no hay chats';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return '¿Eliminar $chatTitle y sus mensajes de este dispositivo? Los correos también se eliminarán de tu buzón. Las copias en otros dispositivos pueden permanecer.';
  }

  @override
  String get chatsDeleteMessagesOption => 'Eliminar también los mensajes';

  @override
  String get chatsDeleteSuccess => 'Chat eliminado.';

  @override
  String get chatsExportNoContent => 'No hay texto para exportar';

  @override
  String get chatsExportShareText => 'Exportación de chat desde Axichat';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return 'Chat con $chatTitle';
  }

  @override
  String get chatsExportSuccess => 'Chat exportado';

  @override
  String get chatsExportIncomplete => 'Exportación guardada con advertencias';

  @override
  String get chatsExportIncompleteMessage =>
      'Parte del contenido del correo o de los archivos adjuntos no se incluyó; consulta warnings.txt en el ZIP.';

  @override
  String get chatsExportFailure => 'No se pudo exportar el chat';

  @override
  String get chatExportWarningTitle => 'Exportar historial del chat';

  @override
  String get chatExportWarningMessage =>
      'Las exportaciones de chat no están cifradas y otras apps o servicios en la nube pueden leerlas.';

  @override
  String get chatsArchivedRestored => 'Chat restaurado';

  @override
  String get chatsArchivedHint =>
      'Chat archivado (Configuración → Chats archivados)';

  @override
  String get chatsVisibleNotice => 'El chat vuelve a ser visible';

  @override
  String get chatsHiddenNotice => 'Chat oculto (usa el filtro para mostrarlo)';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# mensajes sin leer',
      one: '# mensaje sin leer',
      zero: 'Sin mensajes sin leer',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint => 'Pulsa para deseleccionar el chat';

  @override
  String get chatsSemanticsSelectHint => 'Pulsa para seleccionar el chat';

  @override
  String get chatsSemanticsOpenHint => 'Pulsa para abrir el chat';

  @override
  String get chatsHideActions => 'Ocultar acciones del chat';

  @override
  String get chatsShowActions => 'Mostrar acciones del chat';

  @override
  String get chatsSelectedLabel => 'Chat seleccionado';

  @override
  String get chatsSelectLabel => 'Seleccionar chat';

  @override
  String get chatsExportFileLabel => 'conversaciones';

  @override
  String get chatSelectionExportEmptyTitle => 'No hay mensajes para exportar';

  @override
  String get chatSelectionExportEmptyMessage =>
      'Selecciona chats con contenido de texto';

  @override
  String get chatSelectionExportShareText =>
      'Exportaciones de chat desde Axichat';

  @override
  String get chatSelectionExportShareSubject =>
      'Exportación de chats de Axichat';

  @override
  String get chatSelectionExportReadyTitle => 'Exportación guardada';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# chats guardados',
      one: '# chat guardado',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => 'Error de exportación';

  @override
  String get chatSelectionExportFailedMessage =>
      'No se pudieron exportar los chats seleccionados';

  @override
  String get chatSelectionDeleteConfirmTitle => '¿Eliminar chats?';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '¿Eliminar # chats y sus mensajes de este dispositivo? Esto también elimina correo de tu buzón. Las copias en otros dispositivos pueden permanecer.',
      one:
          '¿Eliminar 1 chat y sus mensajes de este dispositivo? Esto también elimina correo de tu buzón. Las copias en otros dispositivos pueden permanecer.',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => 'Crear chat grupal';

  @override
  String get chatsCreateGroupSuccess => 'Chat grupal creado.';

  @override
  String get chatsCreateGroupFailure => 'No se pudo crear el chat grupal.';

  @override
  String get chatsCreateGroupAlreadyExists =>
      'Ya existe un chat grupal con ese nombre.';

  @override
  String get chatsRefreshFailed => 'Sincronización fallida.';

  @override
  String get chatsRoomLabel => 'Sala';

  @override
  String get chatsCreateChatRoomTitle => 'Crear sala de chat';

  @override
  String get chatsCreateChatRoomAction => 'Crear sala';

  @override
  String get chatsRoomNamePlaceholder => 'Nombre';

  @override
  String chatsRoomAccountHint(String account) {
    return 'Este grupo usará $account. Las cuentas vinculadas no pueden crear grupos.';
  }

  @override
  String get chatsRoomNameRequiredError =>
      'El nombre de la sala no puede estar vacío.';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return 'Los nombres de sala no pueden contener $character.';
  }

  @override
  String get chatUnavailable => 'Este chat ya no está disponible.';

  @override
  String get chatsArchiveTitle => 'Archivo';

  @override
  String get chatsArchiveEmpty => 'Aún no hay chats archivados';

  @override
  String calendarTileNow(Object title) {
    return 'Ahora: $title';
  }

  @override
  String calendarTileNext(Object title) {
    return 'Siguiente: $title';
  }

  @override
  String get calendarTileNone => 'No hay tareas próximas';

  @override
  String get calendarViewDayShort => 'D';

  @override
  String get calendarViewWeekShort => 'S';

  @override
  String get calendarViewMonthShort => 'M';

  @override
  String get calendarShowCompleted => 'Mostrar completadas';

  @override
  String get calendarHideCompleted => 'Ocultar completadas';

  @override
  String get rosterAddTooltip => 'Agregar a la lista de contactos';

  @override
  String get rosterAddLabel => 'Contacto';

  @override
  String get rosterAddTitle => 'Agregar contacto';

  @override
  String rosterAddedToContacts(Object user) {
    return '$user se agregó a contactos.';
  }

  @override
  String get rosterEmpty => 'Aún no hay contactos';

  @override
  String get rosterCompose => 'Redactar';

  @override
  String rosterRemoveConfirm(Object jid) {
    return '¿Eliminar $jid de los contactos?';
  }

  @override
  String get rosterInvitesEmpty => 'Aún no hay invitaciones';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return '¿Rechazar invitación de $jid?';
  }

  @override
  String get rosterAddContactTooltip => 'Agregar contacto';

  @override
  String get contactsDisplayNameLabel => 'Nombre para mostrar';

  @override
  String get contactsNewLabel => 'Nuevo';

  @override
  String get contactsLocalOnlyLabel => 'En este dispositivo';

  @override
  String get contactsNoLongerAvailable =>
      'Este contacto ya no está disponible.';

  @override
  String get contactsLoadFailed => 'No se pudieron cargar los contactos.';

  @override
  String get contactsDetailsLoadFailed =>
      'No se pudieron cargar los datos del contacto.';

  @override
  String get contactsDetailsSectionTitle => 'Detalles';

  @override
  String get contactsFolderRoutingDetailLabel => 'Pertenece a';

  @override
  String get contactsAddressLabel => 'Dirección';

  @override
  String get contactsShowAll => 'Mostrar todos los contactos';

  @override
  String get contactsStoredLabel => 'Guardado';

  @override
  String get contactsChatContactLabel => 'Contacto de chat';

  @override
  String get contactsEmailContactLabel => 'Contacto de correo';

  @override
  String get contactsMessagesLabel => 'Mensajes';

  @override
  String get contactsEmailLabel => 'Correo';

  @override
  String get contactsMessagesNameLabel => 'Nombre en mensajes';

  @override
  String get contactsEmailNameLabel => 'Nombre de correo';

  @override
  String get contactsGivenNameLabel => 'Nombre';

  @override
  String get contactsAdditionalNameLabel => 'Segundo nombre';

  @override
  String get contactsFamilyNameLabel => 'Apellido';

  @override
  String get contactsPrefixLabel => 'Prefijo';

  @override
  String get contactsSuffixLabel => 'Sufijo';

  @override
  String get contactsNicknameLabel => 'Apodo';

  @override
  String get contactsOrganizationLabel => 'Organización';

  @override
  String get contactsBirthdayLabel => 'Cumpleaños';

  @override
  String get contactsAnniversaryLabel => 'Aniversario';

  @override
  String get contactsEmailsLabel => 'Direcciones de correo';

  @override
  String get contactsXmppAddressesLabel => 'Direcciones de chat';

  @override
  String get contactsPhonesLabel => 'Números de teléfono';

  @override
  String get contactsUrlsLabel => 'Sitios web';

  @override
  String get contactsPostalAddressesLabel => 'Direcciones';

  @override
  String get contactsNoteLabel => 'Notas';

  @override
  String get contactsOnePerLineHint => 'Una por línea';

  @override
  String get contactsDateValueHint => 'AAAA-MM-DD';

  @override
  String get contactsOpenChat => 'Abrir chat';

  @override
  String get contactsComposeEmail => 'Redactar correo';

  @override
  String get contactsEmailUnavailableLabel =>
      'El correo no está disponible en este momento.';

  @override
  String get contactsRemoveContactLabel => 'Eliminar contacto';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return '¿Eliminar $jid de los contactos?';
  }

  @override
  String get contactsRemoveXmppLabel => 'Eliminar contacto de chat';

  @override
  String get contactsRemoveEmailLabel => 'Eliminar contacto de correo';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return '¿Eliminar $jid de los contactos de correo?';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => 'Introduce una dirección válida.';

  @override
  String get sessionCapabilityChat => 'Mensajería';

  @override
  String get sessionCapabilityEmail => 'Correo';

  @override
  String get sessionCapabilityStatusConnected => 'Conectado';

  @override
  String get sessionCapabilityStatusConnecting => 'Conectando';

  @override
  String get sessionCapabilityStatusError => 'Con error';

  @override
  String get sessionCapabilityStatusOffline => 'Sin conexión';

  @override
  String get sessionCapabilityStatusOff => 'Desactivado';

  @override
  String get sessionCapabilityStatusSyncing => 'Sincronizando';

  @override
  String get emailSyncMessageSyncing => 'Sincronizando correo...';

  @override
  String get emailSyncMessageConnecting =>
      'Conectando con servidores de correo...';

  @override
  String get emailSyncMessageDisconnected =>
      'Desconectado de los servidores de correo.';

  @override
  String get emailSyncMessageGroupMembershipChanged =>
      'La membresía del grupo de correo cambió. Vuelve a abrir el chat.';

  @override
  String get emailSyncMessageHistorySyncing =>
      'Sincronizando historial de correo...';

  @override
  String get emailSyncMessageRetrying =>
      'La sincronización de correo se reintentará pronto...';

  @override
  String get emailSyncMessageRefreshing =>
      'Actualizando la sincronización de correo tras una interrupción…';

  @override
  String get emailSyncMessageRefreshFailed =>
      'No se pudo actualizar la sincronización del correo. Intenta reabrir la app.';

  @override
  String get authChangePasswordPending => 'Actualizando contraseña...';

  @override
  String get authEndpointAdvancedHint => 'Opciones avanzadas';

  @override
  String get authEndpointApiPortPlaceholder => 'Puerto de API';

  @override
  String get authEndpointDescription =>
      'Configura los endpoints XMPP/SMTP para esta cuenta.';

  @override
  String get authEndpointDomainPlaceholder => 'Dominio';

  @override
  String get authEndpointPortPlaceholder => 'Puerto';

  @override
  String get authEndpointRequireDnssecLabel => 'Requerir DNSSEC';

  @override
  String get authEndpointReset => 'Restablecer';

  @override
  String get authEndpointSmtpHostPlaceholder => 'Host SMTP';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => 'Configuración de endpoint';

  @override
  String get authEndpointUseDnsLabel => 'Usar DNS';

  @override
  String get authEndpointUseSrvLabel => 'Usar SRV';

  @override
  String get authEndpointXmppHostPlaceholder => 'Host XMPP';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => 'Cancelando registro...';

  @override
  String calendarAddTaskError(Object details) {
    return 'No se pudo agregar la tarea: $details';
  }

  @override
  String get calendarBackToCalendar => 'Volver al calendario';

  @override
  String get calendarLoadingMessage => 'Cargando calendario...';

  @override
  String get calendarCriticalPathAddTask => 'Agregar tarea';

  @override
  String get calendarCriticalPathAddToTitle => 'Agregar a ruta crítica';

  @override
  String get calendarCriticalPathCreatePrompt =>
      'Crea una ruta crítica para comenzar';

  @override
  String get calendarCriticalPathDragHint =>
      'Arrastra las tareas para reordenar';

  @override
  String get calendarTaskDragShowcaseTitle => 'Arrastra tareas';

  @override
  String get calendarTaskDragShowcaseDescription =>
      'Arrastra tareas a la cuadrícula para programarlas, a las listas para moverlas o reordenarlas, a los bordes de la pantalla para cambiar de página o a la barra inferior para cambiar de vista.';

  @override
  String get calendarTaskDragHoldShowcaseTitle => 'Mantén para arrastrar';

  @override
  String get calendarTaskDragHoldShowcaseDescription =>
      'Mantén pulsada una tarea para empezar a arrastrarla.';

  @override
  String get calendarTaskDragGridDropTipTitle => 'Programar tarea';

  @override
  String get calendarTaskDragGridDropTipDescription =>
      'Suelta en la cuadrícula para programar la tarea.';

  @override
  String get calendarTaskDragListDropTipTitle => 'Mover tarea';

  @override
  String get calendarTaskDragListDropTipDescription =>
      'Suelta en una lista para mover o reordenar la tarea.';

  @override
  String get calendarTaskDragPageEdgeTipTitle => 'Cambiar página';

  @override
  String get calendarTaskDragPageEdgeTipDescription =>
      'Arrastra al borde de la cuadrícula para cambiar de página.';

  @override
  String get calendarTaskDragBottomBarTipTitle => 'Cambiar vista';

  @override
  String get calendarTaskDragBottomBarTipDescription =>
      'Arrastra a la barra inferior para cambiar entre horario y listas de tareas.';

  @override
  String get calendarCriticalPathEmptyTasks =>
      'No hay tareas en esta ruta todavía';

  @override
  String get calendarCriticalPathNameEmptyError => 'Ingresa un nombre';

  @override
  String get calendarCriticalPathNamePlaceholder => 'Nombre de la ruta crítica';

  @override
  String get calendarCriticalPathNamePrompt => 'Nombre';

  @override
  String get calendarCriticalPathTaskOrderTitle => 'Ordenar tareas';

  @override
  String get calendarCriticalPathsAll => 'Todas las rutas';

  @override
  String get calendarCriticalPathsEmpty => 'Aún no hay rutas críticas';

  @override
  String get calendarCriticalPathsNew => 'Nueva ruta crítica';

  @override
  String get calendarCriticalPathRenameTitle => 'Renombrar ruta crítica';

  @override
  String get calendarCriticalPathDeleteTitle => 'Eliminar ruta crítica';

  @override
  String get calendarCriticalPathsTitle => 'Rutas críticas';

  @override
  String get calendarCriticalPathShareAction => 'Compartir en el chat';

  @override
  String get calendarCriticalPathShareTitle => 'Compartir ruta crítica';

  @override
  String get calendarCriticalPathShareSubtitle =>
      'Envía una ruta crítica a un chat.';

  @override
  String get calendarCriticalPathShareTargetLabel => 'Compartir con';

  @override
  String get calendarCriticalPathShareButtonLabel => 'Compartir';

  @override
  String get calendarCriticalPathShareMissingChats =>
      'No hay chats disponibles.';

  @override
  String get calendarCriticalPathShareMissingRecipient =>
      'Selecciona un chat para compartir.';

  @override
  String get calendarCriticalPathShareMissingService =>
      'El uso compartido del calendario no está disponible.';

  @override
  String get calendarCriticalPathShareFailed =>
      'No se pudo compartir la ruta crítica.';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks =>
      'Una ruta crítica necesita al menos dos tareas disponibles antes de poder compartirse.';

  @override
  String get calendarCriticalPathShareSuccess => 'Ruta crítica compartida.';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$completed de $total tareas completadas en orden',
      one: '$completed de $total tarea completada en orden',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint =>
      'Completa las tareas en el orden indicado para avanzar.';

  @override
  String get calendarCriticalPathProgressLabel => 'Progreso';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => 'Enfocar';

  @override
  String get calendarCriticalPathUnfocus => 'Quitar foco';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '\"$name\" está enfocado.';
  }

  @override
  String get calendarCriticalPathCompletedLabel => 'Completadas';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return 'Se añadirá a \"$name\" al guardar';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return 'Se creó \"$name\" y se puso en cola';
  }

  @override
  String get calendarCriticalPathUnavailable =>
      'Las rutas críticas no están disponibles en esta vista.';

  @override
  String get calendarCriticalPathAddAfterSaveFailed =>
      'La tarea se guardó, pero no se pudo añadir a una ruta crítica.';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se añadieron $count tareas a \"$name\".',
      one: 'Añadido a \"$name\".',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se creó \"$name\" y se añadieron las tareas.',
      one: 'Se creó \"$name\" y se añadió la tarea.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No se pudieron añadir las tareas a una ruta crítica.',
      one: 'No se pudo añadir la tarea a una ruta crítica.',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Las tareas ya están en esta ruta crítica.',
      one: 'La tarea ya está en esta ruta crítica.',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed =>
      'No se pudo crear una ruta crítica.';

  @override
  String get calendarTaskSearchTitle => 'Buscar tareas';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return 'Añadir a $name';
  }

  @override
  String get calendarTaskSearchSubtitle =>
      'Busca títulos, descripciones, ubicaciones, categorías, prioridades y fechas límite.';

  @override
  String get calendarTaskSearchAddToSubtitle =>
      'Toca una tarea para añadirla al orden de la ruta crítica.';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt =>
      'Empieza a escribir para buscar tareas';

  @override
  String get calendarTaskSearchEmptyNoResults => 'No hay tareas coincidentes';

  @override
  String get calendarTaskSearchEmptyHint =>
      'Usa filtros como title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => 'Programadas';

  @override
  String get calendarTaskSearchFilterUnscheduled => 'Sin programar';

  @override
  String get calendarTaskSearchFilterReminders => 'Recordatorios';

  @override
  String get calendarTaskSearchFilterOpen => 'Abiertas';

  @override
  String get calendarTaskSearchFilterCompleted => 'Completadas';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return 'Vence $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return 'Vencida · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return '¿Eliminar \"$title\"?';
  }

  @override
  String get calendarErrorTitleEmptyFriendly =>
      'El título no puede estar vacío';

  @override
  String get calendarExportFormatIcsSubtitle =>
      'Úsalo con clientes de calendario';

  @override
  String get calendarExportFormatIcsTitle => 'Exportar .ics';

  @override
  String calendarRemovePathConfirm(Object name) {
    return '¿Quitar esta tarea de \"$name\"?';
  }

  @override
  String get calendarSandboxHint =>
      'Planifica tareas aquí antes de asignarlas a una ruta.';

  @override
  String get chatAlertHide => 'Ocultar';

  @override
  String get chatAlertIgnore => 'Ignorar';

  @override
  String get chatAttachmentTapToLoad => 'Toca para cargar';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return 'Se agregó $recipient';
  }

  @override
  String get chatMessageAddRecipients => 'Agregar destinatarios';

  @override
  String get chatMessageCreateChat => 'Crear chat';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return 'No se pudo crear el chat: $reason';
  }

  @override
  String get chatMessageInfoDevice => 'Dispositivo';

  @override
  String get chatMessageInfoError => 'Se produjo un error';

  @override
  String get chatMessageInfoProtocol => 'Protocolo';

  @override
  String get chatMessageInfoTimestamp => 'Marca de tiempo';

  @override
  String get chatMessageOpenChat => 'Abrir chat';

  @override
  String get chatMessageStatusDisplayed => 'Leído';

  @override
  String get chatMessageStatusReceived => 'Recibido';

  @override
  String get chatMessageStatusSent => 'Enviado';

  @override
  String get commonActions => 'Acciones';

  @override
  String get commonNext => 'Siguiente';

  @override
  String get commonPrevious => 'Anterior';

  @override
  String emailDemoAccountLabel(Object account) {
    return 'Cuenta: $account';
  }

  @override
  String get emailDemoDefaultMessage => 'Hola desde Axichat';

  @override
  String get emailDemoDisplayNameSelf => 'Yo';

  @override
  String get emailDemoErrorMissingPassphrase =>
      'Falta la frase de contraseña de la base de datos.';

  @override
  String get emailDemoErrorMissingPrefix =>
      'Falta el prefijo de la base de datos.';

  @override
  String get emailDemoErrorMissingProfile =>
      'No se encontró un perfil principal. Inicia sesión primero.';

  @override
  String get emailDemoMessageLabel => 'Mensaje de demostración';

  @override
  String get emailDemoProvisionButton => 'Aprovisionar correo';

  @override
  String get emailDemoSendButton => 'Enviar mensaje de demostración';

  @override
  String get emailDemoStatusIdle => 'Inactivo';

  @override
  String emailDemoStatusLabel(Object status) {
    return 'Estado: $status';
  }

  @override
  String get emailDemoStatusLoginToProvision =>
      'Inicia sesión para aprovisionar el correo.';

  @override
  String get emailDemoStatusNotProvisioned => 'Sin aprovisionar';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return 'Error de aprovisionamiento: $error';
  }

  @override
  String get emailDemoStatusProvisionFirst => 'Aprovisiona una cuenta primero.';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return 'Aprovisionado $address';
  }

  @override
  String get emailDemoStatusProvisioning => 'Aprovisionando cuenta de correo…';

  @override
  String get emailDemoStatusReady => 'Listo';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return 'Error al enviar: $error';
  }

  @override
  String get emailDemoStatusSending => 'Enviando mensaje de demostración…';

  @override
  String emailDemoStatusSent(Object id) {
    return 'Mensaje de demostración enviado (id=$id)';
  }

  @override
  String get emailDemoTitle => 'Demostración de transporte de correo';

  @override
  String get verificationAddLabelPlaceholder => 'Añadir etiqueta';

  @override
  String get verificationFingerprintChanged =>
      'La clave de este dispositivo ha cambiado. Comprueba la nueva huella antes de verificar la clave.';

  @override
  String get verificationFailed =>
      'No se pudo actualizar el cifrado. Inténtalo de nuevo.';

  @override
  String get verificationCurrentDevice => 'Dispositivo actual';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'ID: $id';
  }

  @override
  String get verificationNotTrusted => 'No confiable';

  @override
  String get verificationRegenerateDevice => 'Regenerar dispositivo';

  @override
  String get verificationRegenerateWarning => 'Haz esto solo si eres experto.';

  @override
  String get verificationTrustBlind => 'Confianza ciega';

  @override
  String get verificationTrustNone => 'Sin confianza';

  @override
  String get verificationTrustVerified => 'Verificado';

  @override
  String get verificationTrusted => 'Confiable';

  @override
  String get avatarSavedMessage => 'Avatar guardado.';

  @override
  String get avatarOpenError => 'No se pudo abrir ese archivo.';

  @override
  String get avatarReadError => 'No se pudo leer ese archivo.';

  @override
  String get avatarInvalidImageError => 'Ese archivo no es una imagen válida.';

  @override
  String get avatarProcessError => 'No se pudo procesar esa imagen.';

  @override
  String get avatarTemplateLoadError =>
      'No se pudo cargar esa opción de avatar.';

  @override
  String get avatarMissingDraftError => 'Primero elige o crea un avatar.';

  @override
  String get avatarXmppDisconnectedError =>
      'Conéctate a XMPP antes de guardar tu avatar.';

  @override
  String get avatarPublishRejectedError =>
      'Tu servidor rechazó la publicación del avatar.';

  @override
  String get avatarPublishTimeoutError =>
      'La carga del avatar agotó el tiempo. Inténtalo de nuevo.';

  @override
  String get avatarPublishGenericError =>
      'No se pudo publicar el avatar. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get avatarPublishUnexpectedError =>
      'Error inesperado al subir el avatar.';

  @override
  String get avatarCropTitle => 'Recortar y enfocar';

  @override
  String get avatarCropDescription =>
      'Arrastra o cambia el tamaño del cuadrado para definir el recorte. Restablécelo al centro y sigue el círculo para que coincida con el avatar guardado.';

  @override
  String get avatarCropPlaceholder =>
      'Añade una foto o elige un avatar predeterminado para ajustar el encuadre.';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return 'Recorte de $pixels px';
  }

  @override
  String get avatarCropSavedSize => 'Guardado en 256×256 • < 64 KB';

  @override
  String get avatarBackgroundTitle => 'Color de fondo';

  @override
  String get avatarBackgroundDescription =>
      'Usa la rueda o los preajustes para teñir avatares transparentes antes de guardarlos.';

  @override
  String get avatarBackgroundWheelTitle => 'Rueda y hex';

  @override
  String get avatarBackgroundWheelDescription =>
      'Arrastra la rueda o introduce un valor hex.';

  @override
  String get avatarBackgroundTransparent => 'Transparente';

  @override
  String get avatarBackgroundPreview =>
      'Vista previa del tinte circular guardado.';

  @override
  String get avatarDefaultsTitle => 'Avatares predeterminados';

  @override
  String get avatarCategoryAbstract => 'Abstracto';

  @override
  String get avatarCategoryStem => 'STEM';

  @override
  String get avatarCategorySports => 'Deportes';

  @override
  String get avatarCategoryMusic => 'Música';

  @override
  String get avatarCategoryMisc => 'Aficiones y juegos';

  @override
  String avatarTemplateAbstract(Object index) {
    return 'Abstracto $index';
  }

  @override
  String get avatarTemplateAtom => 'Átomo';

  @override
  String get avatarTemplateBeaker => 'Vaso de laboratorio';

  @override
  String get avatarTemplateCompass => 'Brújula';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => 'Engranaje';

  @override
  String get avatarTemplateGlobe => 'Globo';

  @override
  String get avatarTemplateLaptop => 'Portátil';

  @override
  String get avatarTemplateMicroscope => 'Microscopio';

  @override
  String get avatarTemplateRobot => 'Robot';

  @override
  String get avatarTemplateStethoscope => 'Estetoscopio';

  @override
  String get avatarTemplateTelescope => 'Telescopio';

  @override
  String get avatarTemplateArchery => 'Tiro con arco';

  @override
  String get avatarTemplateBaseball => 'Béisbol';

  @override
  String get avatarTemplateBasketball => 'Baloncesto';

  @override
  String get avatarTemplateBoxing => 'Boxeo';

  @override
  String get avatarTemplateCycling => 'Ciclismo';

  @override
  String get avatarTemplateDarts => 'Dardos';

  @override
  String get avatarTemplateFootball => 'Fútbol americano';

  @override
  String get avatarTemplateGolf => 'Golf';

  @override
  String get avatarTemplatePingPong => 'Ping pong';

  @override
  String get avatarTemplateSkiing => 'Esquí';

  @override
  String get avatarTemplateSoccer => 'Fútbol';

  @override
  String get avatarTemplateTennis => 'Tenis';

  @override
  String get avatarTemplateVolleyball => 'Voleibol';

  @override
  String get avatarTemplateDrums => 'Batería';

  @override
  String get avatarTemplateElectricGuitar => 'Guitarra eléctrica';

  @override
  String get avatarTemplateGuitar => 'Guitarra';

  @override
  String get avatarTemplateMicrophone => 'Micrófono';

  @override
  String get avatarTemplatePiano => 'Piano';

  @override
  String get avatarTemplateSaxophone => 'Saxofón';

  @override
  String get avatarTemplateViolin => 'Violín';

  @override
  String get avatarTemplateCards => 'Cartas';

  @override
  String get avatarTemplateChess => 'Ajedrez';

  @override
  String get avatarTemplateChessAlt => 'Ajedrez alt';

  @override
  String get avatarTemplateDice => 'Dados';

  @override
  String get avatarTemplateDiceAlt => 'Dados alt';

  @override
  String get avatarTemplateEsports => 'Deportes electrónicos';

  @override
  String get avatarTemplateSword => 'Espada';

  @override
  String get avatarTemplateVideoGames => 'Videojuegos';

  @override
  String get avatarTemplateVideoGamesAlt => 'Videojuegos alt';

  @override
  String get commonDone => 'Listo';

  @override
  String get commonRename => 'Renombrar';

  @override
  String get calendarHour => 'Hora';

  @override
  String get calendarMinute => 'Minuto';

  @override
  String get calendarPasteTaskHere => 'Pegar tarea aquí';

  @override
  String get calendarQuickAddTask => 'Añadir tarea rápida';

  @override
  String get calendarSplitTaskAt => 'Dividir tarea en';

  @override
  String get calendarAddDayEvent => 'Añadir evento del día';

  @override
  String get calendarZoomOut => 'Alejar (Ctrl/Cmd + -)';

  @override
  String get calendarZoomIn => 'Acercar (Ctrl/Cmd + +)';

  @override
  String get calendarChecklistItem => 'Elemento de lista';

  @override
  String get calendarRemoveItem => 'Eliminar elemento';

  @override
  String get calendarChecklistAddHint => 'Añadir un elemento';

  @override
  String get calendarAddChecklistItem => 'Añadir elemento a la lista';

  @override
  String get calendarRepeatTimes => 'Repeticiones';

  @override
  String get calendarDayEventHint => 'Cumpleaños, festivo o nota';

  @override
  String get calendarOptionalDetails => 'Detalles opcionales';

  @override
  String get calendarDates => 'Fechas';

  @override
  String get calendarTaskEntryHint => '¿Qué hay que hacer?';

  @override
  String get calendarDescriptionLabel => 'Descripción';

  @override
  String get calendarLocationLabel => 'Ubicación';

  @override
  String get calendarSetDeadline => 'Establecer fecha límite';

  @override
  String get calendarTaskTitleHint => 'Título de la tarea';

  @override
  String get calendarDescriptionOptionalHint => 'Descripción (opcional)';

  @override
  String get calendarLocationOptionalHint => 'Ubicación (opcional)';

  @override
  String get calendarCloseTooltip => 'Cerrar';

  @override
  String get calendarBranch => 'Rama';

  @override
  String get calendarPickDifferentTask => 'Elegir otra tarea para este espacio';

  @override
  String get calendarSyncRequest => 'Solicitar';

  @override
  String get calendarSyncPush => 'Enviar';

  @override
  String get calendarImportant => 'Importante';

  @override
  String get calendarUrgent => 'Urgente';

  @override
  String get calendarClearSchedule => 'Limpiar horario';

  @override
  String get calendarEditTaskTooltip => 'Editar tarea';

  @override
  String get calendarDeleteTaskTooltip => 'Eliminar tarea';

  @override
  String get calendarBackToChats => 'Volver a chats';

  @override
  String get calendarBackToLogin => 'Volver al inicio de sesión';

  @override
  String get calendarRemindersSection => 'Recordatorios';

  @override
  String get settingsAutoLoadEmailImages =>
      'Cargar imágenes de correo automáticamente';

  @override
  String get settingsAutoLoadEmailImagesDescription =>
      'Puede revelar tu dirección IP a los remitentes';

  @override
  String get settingsAutoDownloadImages => 'Descargar imágenes automáticamente';

  @override
  String get settingsAutoDownloadImagesDescription =>
      'Se aplica cuando este chat permite descargas automáticas.';

  @override
  String get settingsAutoDownloadVideos => 'Descargar videos automáticamente';

  @override
  String get settingsAutoDownloadVideosDescription =>
      'Se aplica cuando este chat permite descargas automáticas.';

  @override
  String get settingsAutoDownloadDocuments =>
      'Descargar documentos automáticamente';

  @override
  String get settingsAutoDownloadDocumentsDescription =>
      'Se aplica cuando este chat permite descargas automáticas.';

  @override
  String get settingsAutoDownloadArchives =>
      'Descargar archivos comprimidos automáticamente';

  @override
  String get settingsAutoDownloadArchivesDescription =>
      'Se aplica cuando este chat permite descargas automáticas.';

  @override
  String get settingsAutoDownloadScopeAlways => 'Siempre';

  @override
  String get settingsAutoDownloadScopeTrustedContacts =>
      'Solo para contactos de confianza.';

  @override
  String get emailEncryptionBetaLabel => 'Cifrado de correo';

  @override
  String get emailEncryptionBetaChip => 'Experimental';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return 'Activado para $address';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return 'Desactivado para $address';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return 'Desactivado para $address; clave existente en este dispositivo';
  }

  @override
  String get emailEncryptionBetaEnableAction => 'Activar';

  @override
  String get emailEncryptionBetaDisableAction => 'Desactivar';

  @override
  String get emailEncryptionBetaWarningTitle => 'Cifrado de correo';

  @override
  String get emailEncryptionBetaWarningBody =>
      'Activa esto solo si entiendes las claves OpenPGP. Esta configuración de clave es unidireccional: si este dispositivo aún no tiene una clave de cifrado de correo, la clave que importes o crees a continuación se convertirá en la clave propia local para esta cuenta de correo. Trátalo como tu única oportunidad para importar tu propia clave privada para esta cuenta; cuando ya exista una clave propia, Axichat usará esa clave y no ofrecerá reemplazarla aquí. Esta beta puede hacer que el correo electrónico sea menos cómodo: el cifrado es oportunista, no todos los correos salientes se cifrarán y el correo cifrado es más difícil de usar en varios dispositivos. Cada dispositivo debe importar manualmente la misma clave privada; de lo contrario, quizá no pueda leer mensajes cifrados. Este ajuste solo afecta a los envíos por correo. Los envíos normales de chat/XMPP no usan este cifrado OpenPGP de correo a menos que envíes como correo desde el menú de pulsación larga del botón de envío o actives el envío por correo en los ajustes de ese chat. Si quieres la experiencia normal de correo, déjalo desactivado.';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      'Este dispositivo ya tiene una clave OpenPGP de correo para esta cuenta. Al activar esto se usará esa clave existente; Axichat no ofrecerá importar ni reemplazarla aquí. Puedes desactivar la beta más tarde para envíos futuros, pero eso no borrará ni cambiará la clave. Este ajuste solo afecta a los envíos por correo. Los envíos normales de chat/XMPP no usan este cifrado OpenPGP de correo a menos que envíes como correo desde el menú de pulsación larga del botón de envío o actives el envío por correo en los ajustes de ese chat.';

  @override
  String get emailEncryptionBetaChooseActionTitle =>
      'Elegir configuración de clave';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      'Esta es tu única oportunidad para importar tu propia clave privada para esta cuenta. Importa ahora una clave privada OpenPGP ASCII-armored sin cifrar, o crea una clave nueva y guarda el archivo exportado.';

  @override
  String get emailEncryptionBetaImportAction => 'Importar clave';

  @override
  String get emailEncryptionBetaCreateAction => 'Crear clave';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      'Usa una clave privada OpenPGP ASCII-armored sin cifrar. Las claves protegidas con frase de contraseña y las claves .gpg binarias no son compatibles en esta beta.';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      'Ese archivo contiene varias claves privadas posibles. Los archivos exportados necesitan exactamente una clave privada predeterminada.';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      'No se encontró ninguna clave privada OpenPGP ASCII-armored.';

  @override
  String get emailEncryptionBetaImportFailed =>
      'Error al importar la clave. Las claves protegidas con frase de contraseña no son compatibles en esta beta.';

  @override
  String get emailEncryptionBetaExportFailed => 'Error al exportar la clave.';

  @override
  String get emailEncryptionBetaSaveFailed =>
      'No se guardó el archivo de clave.';

  @override
  String get emailEncryptionBetaNoActiveAccount =>
      'Configura el correo antes de activar la beta de cifrado de correo.';

  @override
  String get emailEncryptionBetaActivationSuccess =>
      'La beta de cifrado de correo está activada en este dispositivo.';

  @override
  String get emailEncryptionBetaDisableSuccess =>
      'La beta de cifrado de correo está desactivada para nuevos envíos futuros.';

  @override
  String get emailEncryptionKeyIdentityWarningTitle =>
      'Confirmar identidad de la clave';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return 'Esta clave privada no incluye la dirección de correo activa. Huella: $fingerprint. Identidades: $identities. Continúa solo si verificaste que esta clave pertenece a la cuenta activa.';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities =>
      'No hay identidades en la clave';

  @override
  String get contactEmailEncryptionTitle => 'Clave de cifrado de correo';

  @override
  String get contactEmailEncryptionActive => 'Activa';

  @override
  String get contactEmailEncryptionInactiveBetaOff => 'Guardada';

  @override
  String get contactEmailEncryptionNoKey =>
      'Añade una clave pública del contacto para cifrar nuevos correos futuros cuando tu beta de cifrado de correo esté activada.';

  @override
  String get contactEmailEncryptionNoActiveAccount =>
      'Configura el correo antes de añadir claves públicas de contactos.';

  @override
  String get contactEmailEncryptionAddPublicKey => 'Añadir clave pública';

  @override
  String get contactEmailEncryptionReplacePublicKey =>
      'Reemplazar clave pública';

  @override
  String get contactEmailEncryptionRemovePublicKey => 'Eliminar clave';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return '¿Eliminar la clave pública guardada para $address? Los nuevos correos futuros usarán el comportamiento normal de Autocrypt.';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return 'Huella: $fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle =>
      'Confirmar clave del contacto';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return 'Esta clave pública no incluye $address. Huella: $fingerprint. Identidades: $identities. Continúa solo si verificaste que esta clave pertenece a este contacto.';
  }

  @override
  String get contactEmailEncryptionImportSuccess =>
      'Clave pública del contacto guardada.';

  @override
  String get contactEmailEncryptionRemoveSuccess =>
      'Clave pública del contacto eliminada.';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      'Usa un único archivo de clave pública OpenPGP ASCII-armored sin cifrar.';

  @override
  String get contactEmailEncryptionImportFailed =>
      'Error al importar la clave pública del contacto.';

  @override
  String get contactEmailEncryptionRemoveFailed =>
      'Error al eliminar la clave pública del contacto.';

  @override
  String get emailContactsImportTitle => 'Importar contactos';

  @override
  String get historyCorrectAccountAddress =>
      'Corrige la dirección y vuelve a iniciar sesión. Las conversaciones existentes se conservan en su cuenta original.';

  @override
  String get historyEmailWindow =>
      'Se comprueba la bandeja de entrada por lotes y el correo enviado para el mismo período.';

  @override
  String get historyImportPaused => 'Importación en pausa.';

  @override
  String get historyChooseSentFolder =>
      'Elige la carpeta donde esta cuenta guarda los envíos. Axichat busca el correo enviado en una sola carpeta. Puedes cambiarla más adelante.';

  @override
  String get historyIndexingSent => 'Comprobando fechas en Enviados';

  @override
  String get historyImportingSent => 'Importando correos enviados';

  @override
  String get historyWindowComplete => 'Período completado';

  @override
  String historyInboxCount(int n, int limit) {
    return 'Entrada: $n de hasta $limit revisados';
  }

  @override
  String historySentCount(int n, int total) {
    return 'Enviados: $n de $total revisados';
  }

  @override
  String historySentSince(String date) {
    return 'Enviados desde $date';
  }

  @override
  String historyAddedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n mensajes importados',
      one: '1 mensaje importado',
    );
    return '$_temp0';
  }

  @override
  String historyUnplacedCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n correos omitidos',
      one: '1 correo omitido',
    );
    return '$_temp0';
  }

  @override
  String get historyImportTitle => 'Importar historial de mensajes';

  @override
  String get historyImportDescription =>
      'Elige una cuenta y cuántas entradas anteriores revisar, empezando por las más recientes disponibles.';

  @override
  String get historyImportLimit => 'Mensajes por importación';

  @override
  String get historyImportUnavailable => 'Cuenta no disponible';

  @override
  String get historyImportQueued => 'Esperando para empezar';

  @override
  String get historyImportChecking => 'Consultando el servidor';

  @override
  String get historyImportSaving => 'Guardando mensajes en este dispositivo';

  @override
  String get historyImportMore => 'Hay más historial disponible';

  @override
  String get historyImportEmpty => 'No se encontraron entradas anteriores';

  @override
  String get historyImportExhausted => 'Se llegó al inicio del archivo';

  @override
  String get historyImportFailed =>
      'Importación interrumpida. Puedes reintentar desde la última página guardada.';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return '$checked de hasta $limit revisadas · $added añadidas';
  }

  @override
  String get emailHistoryImportTitle => 'Importar historial de correo';

  @override
  String get emailHistoryImportBannerBody =>
      'Si este buzón ya tiene correo, impórtalo en este dispositivo. Mantén la app abierta hasta que termine la importación. Los buzones grandes pueden tardar un rato.';

  @override
  String get emailHistoryImportBannerAction => 'Importar';

  @override
  String get emailHistoryImportBannerRetry => 'Intentar de nuevo';

  @override
  String get emailHistoryImportBannerDismiss => 'Ahora no';

  @override
  String get emailHistoryImportCompletedTitle =>
      'Revisión del historial de correo terminada';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat terminó de buscar correo antiguo y agregó lo que estaba disponible. Si aún falta correo, ejecútala de nuevo desde $location.';
  }

  @override
  String get emailHistoryImportFailedTitle =>
      'La importación de correo no terminó';

  @override
  String get emailHistoryImportFailedBody =>
      'La importación no pudo terminar. Revisa la conexión, mantén la app abierta e inténtalo de nuevo.';

  @override
  String get emailHistoryImportStartedMessage =>
      'Importación del historial de correo iniciada.';

  @override
  String get emailHistoryImportFailedMessage =>
      'No se pudo iniciar la importación del historial de correo.';

  @override
  String get emailContactsImportSubtitle =>
      'CSVs de Gmail, Outlook, Yahoo o vCards.';

  @override
  String get emailContactsImportFileAccessError =>
      'No se puede acceder al archivo seleccionado.';

  @override
  String get emailContactsImportAction => 'Importar';

  @override
  String get emailContactsImportFormatLabel => 'Formato';

  @override
  String get emailContactsImportFileLabel => 'Archivo';

  @override
  String get emailContactsImportNoFile => 'Ningún archivo seleccionado';

  @override
  String get emailContactsImportChooseFile => 'Elegir archivo';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => 'CSV genérico';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts =>
      'No se encontraron contactos válidos.';

  @override
  String get emailContactsImportAccountRequired =>
      'Configura el correo antes de importar contactos.';

  @override
  String get emailContactsImportEmptyFile =>
      'El archivo seleccionado está vacío.';

  @override
  String get emailContactsImportReadFailure => 'No se pudo leer ese archivo.';

  @override
  String get emailContactsImportFileTooLarge =>
      'Este archivo es demasiado grande para importar.';

  @override
  String get emailContactsImportUnsupportedFile =>
      'Tipo de archivo no compatible.';

  @override
  String get emailContactsImportNoContacts =>
      'No se encontraron contactos en ese archivo.';

  @override
  String get emailContactsImportTooManyContacts =>
      'Este archivo contiene demasiados contactos para importar.';

  @override
  String get emailContactsImportFailed => 'Importación fallida.';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return 'Se importaron $imported contactos. $duplicates duplicados, $invalid no válidos, $failed fallidos.';
  }

  @override
  String get fanOutErrorNoRecipients => 'Selecciona al menos un destinatario.';

  @override
  String get fanOutErrorResolveFailed =>
      'No se pudieron resolver los destinatarios.';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return 'Demasiados destinatarios (máx. $max).';
  }

  @override
  String get fanOutErrorEmptyMessage =>
      'Agrega un mensaje o un adjunto antes de enviar.';

  @override
  String get emailForwardingGuideTitle => 'Reenviar correo existente';

  @override
  String get emailForwardingGuideSubtitle =>
      'Reenvía correo desde Gmail, Outlook o cualquier proveedor.';

  @override
  String get emailForwardingWelcomeTitle => 'Bienvenido a Axichat';

  @override
  String get emailForwardingGuideIntro =>
      'Recibe mensajes reenviados en tu dirección Axichat. El reenvío no sincroniza el buzón original ni permite enviar desde esa dirección.';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle =>
      'Configurar el reenvío';

  @override
  String get emailForwardingGuideAddressHint =>
      'Introduce esta dirección en la configuración de reenvío de tu proveedor.';

  @override
  String get emailForwardingGuideAddressFallback =>
      'Aquí aparecerá tu dirección de Axichat.';

  @override
  String get emailForwardingGuideLinksTitle =>
      'Esto debe hacerse en tu cliente de correo existente. Tu proveedor debería tener instrucciones. Si usas Gmail u Outlook, aquí están sus guías:';

  @override
  String get emailForwardingGuideLinksSubtitle =>
      'Busca en la ayuda de tu proveedor o empieza aquí:';

  @override
  String get emailForwardingWelcomeSetupFrom => 'Configurar reenvío desde:';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      'Si usas otro proveedor, su sitio web también debería tener instrucciones.';

  @override
  String get emailForwardingGuideNotificationsTitle =>
      'Notificaciones de mensajes';

  @override
  String get emailForwardingGuideSettingsHint =>
      'Esto se puede hacer más tarde en los ajustes.';

  @override
  String get emailForwardingGuideSkipLabel => 'Omitir por ahora';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => 'Elegir texto para añadir';

  @override
  String get notificationChannelMessages => 'Mensajes';

  @override
  String get notificationNewMessageTitle => 'Nuevo mensaje';

  @override
  String get notificationNewEmailTitle => 'Nuevo correo';

  @override
  String get notificationOpenAction => 'Abrir notificación';

  @override
  String get notificationAttachmentLabel => 'Adjunto';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return 'Adjunto: $filename';
  }

  @override
  String get notificationReactionFallback => 'Nueva reacción';

  @override
  String notificationReactionLabel(String reaction) {
    return 'Reacción: $reaction';
  }

  @override
  String get notificationWebxdcFallback => 'Nueva actualización';

  @override
  String get notificationBackgroundConnectionDisabledTitle =>
      'Conexión en segundo plano desactivada';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android bloqueó el servicio de mensajes de Axichat. Vuelve a habilitar los permisos de superposición y optimización de batería para restaurar la mensajería en segundo plano.';

  @override
  String get calendarReminderDeadlineNow => 'Vence ahora';

  @override
  String calendarReminderDueIn(Object duration) {
    return 'Vence en $duration';
  }

  @override
  String get calendarReminderStartingNow => 'Empieza ahora';

  @override
  String calendarReminderStartsIn(Object duration) {
    return 'Empieza en $duration';
  }

  @override
  String get calendarReminderHappeningToday => 'Sucede hoy';

  @override
  String calendarReminderIn(Object duration) {
    return 'En $duration';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count días',
      one: '$count día',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count horas',
      one: '$count hora',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutos',
      one: '$count minuto',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => 'Exportar calendario';

  @override
  String get calendarBackupCalendar =>
      'Crear copia de seguridad del calendario';

  @override
  String get calendarImportCalendar => 'Importar calendario';

  @override
  String get calendarSyncStatusSyncing => 'Sincronizando...';

  @override
  String get calendarSyncStatusFailed => 'Sincronización fallida';

  @override
  String get calendarSyncStatusSynced => 'Sincronizado';

  @override
  String get calendarSyncStatusIdle => 'Aún no sincronizado';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return 'Dividir tarea a las $time';
  }

  @override
  String get calendarSplitSelectTime => 'Seleccionar hora de división';

  @override
  String get calendarTaskMarkIncomplete => 'Marcar como incompleta';

  @override
  String get calendarTaskCompleteAction => 'Completar';

  @override
  String get calendarTaskMarkComplete => 'Marcar como completa';

  @override
  String get calendarTaskRemoveImportant => 'Quitar marca importante';

  @override
  String get calendarTaskMarkImportant => 'Marcar como importante';

  @override
  String get calendarTaskRemoveUrgent => 'Quitar marca urgente';

  @override
  String get calendarTaskMarkUrgent => 'Marcar como urgente';

  @override
  String get calendarDeselectTask => 'Deseleccionar tarea';

  @override
  String get calendarAddTaskToSelection => 'Añadir tarea a la selección';

  @override
  String get calendarSelectTask => 'Seleccionar tarea';

  @override
  String get calendarDeselectAllRepeats =>
      'Deseleccionar todas las repeticiones';

  @override
  String get calendarAddAllRepeats => 'Añadir todas las repeticiones';

  @override
  String get calendarSelectAllRepeats => 'Seleccionar todas las repeticiones';

  @override
  String get calendarAddToSelection => 'Añadir a la selección';

  @override
  String get calendarSelectAllTasks => 'Seleccionar todas las tareas';

  @override
  String get calendarExitSelectionMode => 'Salir del modo de selección';

  @override
  String get calendarSplitTask => 'Dividir tarea';

  @override
  String get calendarCopyTemplate => 'Copiar plantilla';

  @override
  String calendarTaskAddedMessage(Object title) {
    return 'Tarea \"$title\" añadida';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tareas añadidas',
      one: '# tarea añadida',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return 'Tarea \"$title\" eliminada';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tareas eliminadas',
      one: '# tarea eliminada',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => 'Tarea eliminada';

  @override
  String get calendarDeadlinePlaceholder =>
      'Establecer fecha límite (opcional)';

  @override
  String get calendarTaskDescriptionHint => 'Descripción (opcional)';

  @override
  String get calendarTaskLocationHint => 'Ubicación (opcional)';

  @override
  String get calendarPickDateLabel => 'Elegir fecha';

  @override
  String get calendarPickTimeLabel => 'Elegir hora';

  @override
  String get calendarReminderLabel => 'Recordatorio';

  @override
  String get calendarEditDayEventTitle => 'Editar evento del día';

  @override
  String get calendarNewDayEventTitle => 'Nuevo evento del día';

  @override
  String get commonAdd => 'Añadir';

  @override
  String get commonTitle => 'Título';

  @override
  String get calendarShareUnavailable =>
      'El uso compartido del calendario no está disponible.';

  @override
  String get calendarShareAvailability => 'Compartir disponibilidad';

  @override
  String get calendarShortcutUndo => 'Ctrl/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Ctrl/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip ($shortcut)';
  }

  @override
  String get calendarDragCanceled => 'Arrastre cancelado';

  @override
  String get calendarDensity => 'Densidad del calendario';

  @override
  String get calendarZoomLabelCompact => 'Compacto';

  @override
  String get calendarZoomLabelComfort => 'Cómodo';

  @override
  String get calendarZoomLabelExpanded => 'Expandido';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '${minutes}m';
  }

  @override
  String get calendarGuestModeNotice =>
      'Modo invitado: las tareas se guardan solo en este dispositivo';

  @override
  String get calendarGuestTryAction => 'Probar calendario de invitado';

  @override
  String get calendarGuestSignUpToSync => 'Regístrate para sincronizar';

  @override
  String get calendarGuestExportNoData =>
      'No hay datos del calendario para exportar.';

  @override
  String get calendarGuestExportTitle => 'Exportar calendario de invitado';

  @override
  String get calendarGuestExportShareSubject =>
      'Exportación del calendario de invitado de Axichat';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Exportación del calendario de invitado de Axichat ($format)';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return 'Error al exportar el calendario: $error';
  }

  @override
  String get calendarGuestImportTitle => 'Importar calendario';

  @override
  String get calendarGuestImportWarningMessage =>
      'La importación combinará datos y sobrescribirá los elementos coincidentes en tu calendario actual. ¿Continuar?';

  @override
  String get calendarGuestImportConfirmLabel => 'Importar';

  @override
  String get calendarGuestImportFileAccessError =>
      'No se puede acceder al archivo seleccionado.';

  @override
  String get calendarGuestImportNoData =>
      'No se detectaron datos de calendario en el archivo seleccionado.';

  @override
  String get calendarGuestImportFailed =>
      'La importación no pudo aplicar los cambios.';

  @override
  String get calendarGuestImportSuccess => 'Datos del calendario importados.';

  @override
  String get calendarGuestImportNoTasks =>
      'No se detectaron tareas en el archivo seleccionado.';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# tareas',
      one: '# tarea',
    );
    return 'Se importaron $_temp0.';
  }

  @override
  String calendarGuestImportError(Object error) {
    return 'Falló la importación: $error';
  }

  @override
  String get blocklistEmpty => 'Nadie bloqueado';

  @override
  String get chatMessageSubjectLabel => 'Asunto';

  @override
  String get chatMessageRecipientsLabel => 'Destinatarios';

  @override
  String get chatMessageAlsoSentToLabel => 'También enviado a';

  @override
  String chatMessageFromLabel(Object sender) {
    return 'De $sender';
  }

  @override
  String get chatMessageReactionsLabel => 'Reacciones';

  @override
  String get commonClearSelection => 'Borrar selección';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seleccionados',
      one: '$count seleccionado',
    );
    return '$_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'Huella OMEMO del dispositivo';

  @override
  String get profileFingerprintUnavailable => 'Huella no disponible';

  @override
  String get axiVersionCurrentFeatures => 'Funciones actuales:';

  @override
  String get axiVersionCurrentFeaturesList => 'Mensajería, presencia';

  @override
  String get axiVersionComingNext => 'Próximamente:';

  @override
  String get axiVersionComingNextList => 'Chat grupal, multimedia';

  @override
  String get commonMoreOptions => 'Más opciones';

  @override
  String get commonAreYouSure => '¿Estás seguro?';

  @override
  String get commonAll => 'Todos';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get languageEnglish => 'Inglés';

  @override
  String get languageGerman => 'Alemán';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageFrench => 'Francés';

  @override
  String get languageChineseSimplified => 'Chino simplificado';

  @override
  String get languageChineseHongKong => 'Chino (Hong Kong)';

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
  String get transferStageSelecting => 'Elegir destino';

  @override
  String get transferStageReading => 'Leyendo';

  @override
  String get transferStageDecoding => 'Decodificando';

  @override
  String get transferStagePreparing => 'Preparando';

  @override
  String get transferStageEncoding => 'Codificando';

  @override
  String get transferStageWriting => 'Escribiendo';

  @override
  String get transferCancelled => 'Cancelado';

  @override
  String get transferSaved => 'Guardado';

  @override
  String get transferReplaceTitle => '¿Reemplazar el archivo existente?';

  @override
  String transferReplaceMessage(String path) {
    return 'Al reemplazar este archivo, se perderá su contenido actual de forma permanente.\n$path';
  }

  @override
  String get transferReplace => 'Reemplazar';

  @override
  String get transferOpenFolder => 'Abrir carpeta';

  @override
  String get transferOpenFailed =>
      'No se pudo abrir el archivo guardado ni la carpeta.';

  @override
  String transferOpenInFiles(String filename) {
    return 'Abre el archivo en la aplicación Archivos.\n$filename';
  }

  @override
  String get transferFailed => 'No se pudo guardar';

  @override
  String get calendarImportFormatsDescription =>
      'Importa calendarios .ics o restaura una copia de Axichat en .json.';

  @override
  String get calendarExportIcsDescription =>
      'Para usar en otras aplicaciones de calendario.';

  @override
  String get calendarBackupJsonDescription =>
      'Copia más completa de Axichat para restaurar aquí.';

  @override
  String get calendarTransferNoDataExport =>
      'No hay datos de calendario disponibles para exportar.';

  @override
  String get calendarTransferExportSubject =>
      'Exportación de calendario de Axichat';

  @override
  String calendarTransferExportText(String format) {
    return 'Exportación de calendario de Axichat ($format)';
  }

  @override
  String get calendarTransferExportReady => 'Exportación guardada.';

  @override
  String calendarTransferExportFailed(String error) {
    return 'Error al exportar el calendario: $error';
  }

  @override
  String get calendarTransferImportWarning =>
      'La importación añade elementos nuevos y aplica los cambios guardados a los elementos coincidentes. Estos pueden actualizarse o eliminarse.';

  @override
  String get calendarTransferImportConfirm => 'Importar';

  @override
  String get calendarTransferFileAccessFailed =>
      'No se puede acceder al archivo seleccionado.';

  @override
  String get calendarTransferNoDataImport =>
      'No se detectaron datos de calendario en el archivo seleccionado.';

  @override
  String get calendarTransferImportFailed =>
      'No se pudieron aplicar los cambios de la importación.';

  @override
  String get calendarTransferImportSuccess => 'Datos de calendario importados.';

  @override
  String get calendarTransferNoTasksDetected =>
      'No se detectaron tareas en el archivo seleccionado.';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Se importó $count tarea$_temp0.';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return 'Falló la importación: $error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => 'Ventanas de disponibilidad';

  @override
  String get calendarAvailabilityWindowsSubtitle =>
      'Define los rangos de tiempo que quieres compartir.';

  @override
  String get calendarAvailabilityWindowsLabel => 'Ventanas';

  @override
  String get calendarAvailabilityNoWindows => 'Aún no hay ventanas.';

  @override
  String get calendarAvailabilityWindowLabel => 'Ventana';

  @override
  String get calendarAvailabilitySummaryLabel => 'Resumen';

  @override
  String get calendarAvailabilitySummaryHint => 'Etiqueta opcional';

  @override
  String get calendarAvailabilityNotesLabel => 'Notas';

  @override
  String get calendarAvailabilityNotesHint => 'Detalles opcionales';

  @override
  String get calendarAvailabilityAddWindow => 'Añadir ventana';

  @override
  String get calendarAvailabilitySaveWindows => 'Guardar ventanas';

  @override
  String get calendarAvailabilityEmptyWindowsError =>
      'Añade al menos una ventana de disponibilidad.';

  @override
  String get calendarAvailabilityInvalidRangeError =>
      'Revisa los rangos de las ventanas antes de guardar.';

  @override
  String get calendarTaskShareTitle => 'Compartir tarea';

  @override
  String get calendarTaskShareSubtitle => 'Envía esta tarea a un chat.';

  @override
  String get calendarTaskShareTarget => 'Compartir con';

  @override
  String get calendarTaskShareMissingChats => 'No hay chats disponibles.';

  @override
  String get calendarTaskShareMissingRecipient =>
      'Selecciona un chat para compartir.';

  @override
  String get calendarTaskShareServiceUnavailable =>
      'El uso compartido del calendario no está disponible.';

  @override
  String get calendarTaskShareSendFailed => 'No se pudo compartir la tarea.';

  @override
  String get calendarTaskShareSuccess => 'Tarea compartida.';

  @override
  String get commonTimeJustNow => 'Justo ahora';

  @override
  String commonTimeMinutesAgo(int count) {
    return 'Hace $count min';
  }

  @override
  String commonTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Hace $count hora$_temp0';
  }

  @override
  String commonTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Hace $count día$_temp0';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 's',
      one: '',
    );
    return 'Hace $count semana$_temp0';
  }

  @override
  String get commonTimeMonthsAgo => 'Hace meses';

  @override
  String get connectivityStatusConnected => 'Conectado';

  @override
  String get connectivityStatusConnecting => 'Conectando...';

  @override
  String get connectivityStatusNotConnected => 'No conectado.';

  @override
  String get connectivityStatusFailed => 'Error al conectar.';

  @override
  String get commonShare => 'Compartir';

  @override
  String get commonRecipients => 'Destinatarios';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => 'propietario';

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
    return '$count hora$_temp0';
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
  String get calendarAvailabilityShareTitle => 'Compartir disponibilidad';

  @override
  String get calendarAvailabilityShareSubtitle =>
      'Elige un rango, edita libre/ocupado y luego comparte.';

  @override
  String get calendarAvailabilityShareChatSubtitle =>
      'Elige un rango, edita libre/ocupado y luego comparte en este chat.';

  @override
  String get calendarAvailabilityShareRangeLabel => 'Rango';

  @override
  String get calendarAvailabilityShareEditHint =>
      'Toca para dividir, arrastra para cambiar el tamaño o alterna libre/ocupado.';

  @override
  String get calendarAvailabilityShareSavePreset => 'Guardar como preset';

  @override
  String get calendarAvailabilitySharePresetNameTitle =>
      'Guardar hoja libre/ocupado';

  @override
  String get calendarAvailabilitySharePresetNameLabel => 'Nombre';

  @override
  String get calendarAvailabilitySharePresetNameHint => 'Horario del equipo';

  @override
  String get calendarAvailabilitySharePresetNameMissing =>
      'Ingresa un nombre para guardar esta hoja.';

  @override
  String get calendarAvailabilityShareInvalidRange =>
      'Selecciona un rango válido para compartir.';

  @override
  String get calendarAvailabilityShareMissingJid =>
      'El uso compartido del calendario no está disponible.';

  @override
  String get calendarAvailabilityShareRecipientsRequired =>
      'Selecciona al menos un destinatario.';

  @override
  String get calendarAvailabilityShareMissingChats =>
      'No hay chats disponibles.';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable =>
      'La disponibilidad no se puede enviar a Notas.';

  @override
  String get calendarAvailabilityShareSuccess => 'Disponibilidad compartida.';

  @override
  String get calendarAvailabilityShareFailed =>
      'No se pudo compartir la disponibilidad.';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      'No se pudo resolver la zona horaria de este calendario. No se envió nada.';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime =>
      'La disponibilidad solo se puede compartir con fechas y horas absolutas.';

  @override
  String get calendarAvailabilitySharePartialFailure =>
      'Algunos envíos no se pudieron enviar.';

  @override
  String get calendarAvailabilitySharePresetLabel => 'Hojas recientes';

  @override
  String get calendarAvailabilitySharePresetEmpty =>
      'Aún no hay hojas recientes.';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return 'Compartido $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty =>
      'No hay intervalos de disponibilidad.';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return 'y $count más';
  }

  @override
  String get calendarTaskTitleRequired =>
      'Ingresa un título de tarea antes de continuar.';

  @override
  String calendarTaskTitleTooLong(int max) {
    return 'El título de la tarea es demasiado largo. Usa menos de $max caracteres.';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return 'Los títulos de tareas están limitados a $max caracteres. Acorta este texto o mueve los detalles a la descripción antes de guardar.';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit caracteres';
  }

  @override
  String get axiVersionWelcomeTitle => 'Bienvenido a Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle => 'Sincronizacion de calendario';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      'Instantanea del calendario no disponible. Exporta el JSON del calendario desde otro dispositivo e importalo aqui para restaurar.';

  @override
  String get calendarSyncWarningArchiveTitle => 'Sincronizacion de calendario';

  @override
  String get calendarSyncWarningArchiveMessage =>
      'La sincronizacion del historial del calendario esta incompleta. Axichat lo reintentara automaticamente.';

  @override
  String commonLabelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => 'Hora solicitada';

  @override
  String get calendarAvailabilityShareFallback => 'Disponibilidad compartida';

  @override
  String get calendarAvailabilityRequestFallback =>
      'Solicitud de disponibilidad';

  @override
  String get calendarAvailabilityResponseAcceptedFallback =>
      'Disponibilidad aceptada';

  @override
  String get calendarAvailabilityResponseDeclinedFallback =>
      'Disponibilidad rechazada';

  @override
  String get calendarFreeBusyFree => 'Libre';

  @override
  String get calendarFreeBusyBusy => 'Ocupado';

  @override
  String get calendarFreeBusyTentative => 'Tentativo';

  @override
  String get calendarFreeBusyEditTitle => 'Editar disponibilidad';

  @override
  String get calendarFreeBusyEditSubtitle =>
      'Ajusta el rango de tiempo y el estado.';

  @override
  String get calendarFreeBusyToggleLabel => 'Libre/Ocupado';

  @override
  String get calendarFreeBusySplitLabel => 'Dividir';

  @override
  String get calendarFreeBusySplitTooltip => 'Dividir segmento';

  @override
  String get calendarFreeBusyMarkFree => 'Marcar como libre';

  @override
  String get calendarFreeBusyMarkBusy => 'Marcar como ocupado';

  @override
  String get calendarFreeBusyRangeLabel => 'Rango';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday, $day';
  }

  @override
  String get calendarFragmentChecklistLabel => 'Lista de verificacion';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return 'Lista de verificacion: $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return 'Lista de verificacion: $summary y $count mas';
  }

  @override
  String get calendarFragmentRemindersLabel => 'Recordatorios';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return 'Inicio: $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return 'Fecha limite: $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return 'Recordatorios: $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => 'Evento sin titulo';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (Evento de dia: $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (Ventana: $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => 'Ruta critica';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return 'Ruta critica: $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total hecho';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (Ruta critica: $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (Disponibilidad: $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return 'Disponibilidad: $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count mas';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value %';
  }

  @override
  String get commonStart => 'Inicio';

  @override
  String get commonEnd => 'Fin';

  @override
  String get commonSelectStart => 'Seleccionar inicio';

  @override
  String get commonSelectEnd => 'Seleccionar fin';

  @override
  String get commonTimeLabel => 'Hora';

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
    return '$head y $tail';
  }

  @override
  String get calendarAlarmsTitle => 'Alarmas';

  @override
  String get calendarAlarmsHelper =>
      'Los recordatorios se exportan como alarmas de visualización.';

  @override
  String get calendarAlarmsEmpty => 'Aún no hay alarmas';

  @override
  String get calendarAlarmAddTooltip => 'Agregar alarma';

  @override
  String get calendarAlarmRemoveTooltip => 'Eliminar alarma';

  @override
  String calendarAlarmItemLabel(int index) {
    return 'Alarma $index';
  }

  @override
  String get calendarAlarmActionLabel => 'Acción';

  @override
  String get calendarAlarmActionDisplay => 'Mostrar';

  @override
  String get calendarAlarmActionAudio => 'Sonido';

  @override
  String get calendarAlarmActionEmail => 'Correo';

  @override
  String get calendarAlarmActionProcedure => 'Procedimiento';

  @override
  String get calendarAlarmActionProcedureHelper =>
      'Las acciones de alarmas de procedimiento no se importan.';

  @override
  String get calendarAlarmTriggerLabel => 'Disparador';

  @override
  String get calendarAlarmTriggerRelative => 'Relativo';

  @override
  String get calendarAlarmTriggerAbsolute => 'Absoluto';

  @override
  String get calendarAlarmAbsolutePlaceholder => 'Seleccionar fecha y hora';

  @override
  String get calendarAlarmRelativeToLabel => 'Relativo a';

  @override
  String get calendarAlarmRelativeToStart => 'Inicio';

  @override
  String get calendarAlarmRelativeToEnd => 'Fin';

  @override
  String get calendarAlarmDirectionLabel => 'Dirección';

  @override
  String get calendarAlarmDirectionBefore => 'Antes';

  @override
  String get calendarAlarmDirectionAfter => 'Después';

  @override
  String get calendarAlarmOffsetLabel => 'Desfase';

  @override
  String get calendarAlarmOffsetHint => 'Cantidad';

  @override
  String get calendarAlarmRepeatLabel => 'Repetir';

  @override
  String get calendarAlarmRepeatCountHint => 'Veces';

  @override
  String get calendarAlarmRepeatEveryLabel => 'Cada';

  @override
  String get calendarAlarmRecipientsLabel => 'Destinatarios';

  @override
  String get calendarAlarmRecipientAddressHint => 'Agregar correo';

  @override
  String get calendarAlarmRecipientNameHint => 'Nombre (opcional)';

  @override
  String get calendarAlarmRecipientRemoveTooltip => 'Eliminar destinatario';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => 'Confirmado';

  @override
  String get calendarAlarmUnitMinutes => 'Minutos';

  @override
  String get calendarAlarmUnitHours => 'Horas';

  @override
  String get calendarAlarmUnitDays => 'Días';

  @override
  String get calendarAlarmUnitWeeks => 'Semanas';

  @override
  String get taskShareTitleFallback => 'Tarea sin título';

  @override
  String taskShareTitleLabel(String title) {
    return 'Tarea \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return 'Tarea \"$title\" ($qualifiers)';
  }

  @override
  String get taskShareQualifierDone => 'hecho';

  @override
  String get taskSharePriorityImportant => 'importante';

  @override
  String get taskSharePriorityUrgent => 'urgente';

  @override
  String get taskSharePriorityCritical => 'crítica';

  @override
  String taskShareLocationClause(String location) {
    return ' en $location';
  }

  @override
  String get taskShareScheduleNoTime => ' sin hora establecida';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' el $date de $startTime a $endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' desde $startDateTime hasta $endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' el $date a las $time durante $duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' el $date a las $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' termina $dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' día por medio';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count días',
      one: 'día',
    );
    return ' cada $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count días laborables',
      one: 'día laborable',
    );
    return ' cada $_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semanas',
      one: 'semana',
    );
    return ' cada $_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count meses',
      one: 'mes',
    );
    return ' cada $_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' cada dos años';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count años',
      one: 'año',
    );
    return ' cada $_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' en $days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' hasta $date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' por $count ocurrencias';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return ', vence el $dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' Notas: $notes.';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' Cambios: $changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return 'mover a $dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return 'durante $duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return 'termina a las $dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return 'prioridad $priority';
  }

  @override
  String get taskShareOverrideCancelled => 'cancelada';

  @override
  String get taskShareOverrideDone => 'hecho';

  @override
  String taskShareOverrideRenameTo(String title) {
    return 'renombrar a \"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return 'notas \"$notes\"';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return 'ubicación \"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => 'sin cambios';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return 'El $dateTime: $actions';
  }

  @override
  String get calendarTaskCopiedToClipboard => 'Tarea copiada al portapapeles';

  @override
  String get calendarTaskSplitRequiresSchedule =>
      'La tarea debe estar programada para dividirla.';

  @override
  String get calendarTaskSplitTooShort =>
      'La tarea es demasiado corta para dividirla.';

  @override
  String get calendarTaskSplitUnable =>
      'No se puede dividir la tarea en ese momento.';

  @override
  String get calendarDayEventsLabel => 'Eventos del dia';

  @override
  String get calendarCompletedLabel => 'Completado';

  @override
  String get calendarDeadlineDueToday => 'Vence hoy';

  @override
  String get calendarDeadlineDueTomorrow => 'Vence manana';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_tareas';

  @override
  String get chatTaskViewTitle => 'Detalles de la tarea';

  @override
  String get chatTaskViewSubtitle => 'Archivo adjunto de calendario.';

  @override
  String get chatTaskViewPreviewLabel => 'Vista previa';

  @override
  String get chatTaskViewActionsLabel => 'Acciones de la tarea';

  @override
  String get chatTaskViewCopyLabel => 'Copiar al calendario';

  @override
  String get chatTaskCopyTitle => 'Copiar tarea';

  @override
  String get chatTaskCopySubtitle => 'Elige a que calendarios se debe enviar.';

  @override
  String get chatTaskCopyPreviewLabel => 'Vista previa';

  @override
  String get chatTaskCopyCalendarsLabel => 'Calendarios';

  @override
  String get chatTaskCopyPersonalLabel => 'Agregar al calendario personal';

  @override
  String get chatTaskCopyChatLabel => 'Agregar al calendario del chat';

  @override
  String get chatTaskCopyConfirmLabel => 'Copiar';

  @override
  String get chatTaskCopyMissingSelectionMessage =>
      'Selecciona al menos un calendario.';

  @override
  String get chatCriticalPathCopyTitle => 'Copiar ruta critica';

  @override
  String get chatCriticalPathCopySubtitle =>
      'Elige a que calendarios se debe enviar.';

  @override
  String get chatCriticalPathCopyPreviewLabel => 'Vista previa';

  @override
  String get chatCriticalPathCopyCalendarsLabel => 'Calendarios';

  @override
  String get chatCriticalPathCopyPersonalLabel =>
      'Agregar al calendario personal';

  @override
  String get chatCriticalPathCopyChatLabel => 'Agregar al calendario del chat';

  @override
  String get chatCriticalPathCopyConfirmLabel => 'Copiar';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage =>
      'Selecciona al menos un calendario.';

  @override
  String get chatCriticalPathCopyUnavailableMessage =>
      'El calendario no esta disponible.';

  @override
  String get chatCriticalPathCopySuccessMessage => 'Ruta critica copiada.';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => 'Mensajes mostrados';

  @override
  String get chatFilterDirectOnlyLabel => 'Solo directos';

  @override
  String get chatFilterAllLabel => 'Todos';

  @override
  String get calendarFragmentTaskLabel => 'Tarea';

  @override
  String get calendarFragmentDayEventLabel => 'Evento de dia';

  @override
  String get calendarFragmentFreeBusyLabel => 'Libre/ocupado';

  @override
  String get calendarFragmentAvailabilityLabel => 'Disponibilidad';

  @override
  String get calendarFragmentScheduledLabel => 'Programado';

  @override
  String get calendarFragmentDueLabel => 'Vence';

  @override
  String get calendarFragmentUntitledLabel => 'Sin titulo';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'y $count mas',
      one: 'y 1 mas',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => ': ';

  @override
  String get commonUnknownLabel => 'Desconocido';

  @override
  String get commonYesLabel => 'Sí';

  @override
  String get commonNoLabel => 'No';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => 'Direccion del remitente';

  @override
  String get chatMessageEncrypted => 'Mensaje cifrado';

  @override
  String get chatMessageUnencrypted => 'Mensaje sin cifrar';

  @override
  String get chatMessageDetailsMetadataLabel => 'Metadatos del mensaje';

  @override
  String get chatMessageDetailsHeadersLabel => 'Encabezados sin formato';

  @override
  String get chatMessageDetailsHeadersActionLabel => 'Ver encabezados';

  @override
  String get chatMessageDetailsHeadersNote =>
      'Los encabezados se cargan del mensaje RFC822 original.';

  @override
  String get chatMessageDetailsHeadersLoadingLabel => 'Cargando encabezados...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel =>
      'Encabezados no disponibles.';

  @override
  String get chatMessageDetailsDebugDumpLabel =>
      'Volcado de depuracion de Delta';

  @override
  String get chatMessageDetailsDebugDumpActionLabel =>
      'Ver volcado de depuracion';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      'Muestra los campos almacenados por Axichat y la carga util del mensaje analizada por Delta. Esta no es la fuente MIME sin procesar completa.';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel =>
      'Cargando volcado de depuracion...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel =>
      'Volcado de depuracion no disponible.';

  @override
  String get chatMessageDetailsStanzaIdLabel => 'ID de stanza';

  @override
  String get chatMessageDetailsOriginIdLabel => 'ID de origen';

  @override
  String get chatMessageDetailsOccupantIdLabel => 'ID de ocupante';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'ID de cuenta Delta';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'ID de mensaje Delta';

  @override
  String get chatMessageDetailsLocalIdLabel => 'ID de mensaje local';

  @override
  String get chatCalendarFragmentShareDeniedMessage =>
      'Las tarjetas de calendario estan deshabilitadas para tu rol en esta sala.';

  @override
  String get chatAvailabilityRequestAccountMissingMessage =>
      'Las solicitudes de disponibilidad no estan disponibles ahora.';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage =>
      'La disponibilidad no esta disponible para chats de correo.';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage =>
      'La hora solicitada de disponibilidad no es valida.';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage =>
      'El calendario no esta disponible.';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      'El calendario del chat no esta disponible.';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => 'Tiempo solicitado';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => 'CC';

  @override
  String get chatEmailDeliveryInfoLabel => 'Envío por correo';

  @override
  String get chatInviteRoomFallbackLabel => 'chat grupal';

  @override
  String get chatInviteBodyLabel => 'Has sido invitado a un chat grupal';

  @override
  String get chatInviteRevokedLabel => 'Invitacion revocada';

  @override
  String get chatInviteAcceptedLabel => 'Invitacion aceptada';

  @override
  String chatInviteActionLabel(String roomName) {
    return 'Unirse a \'$roomName\'';
  }

  @override
  String get chatInviteActionFallbackLabel => 'Unirse';

  @override
  String get chatInviteConfirmTitle => 'Aceptar invitacion?';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return 'Unirse a \'$roomName\'?';
  }

  @override
  String get chatInviteConfirmLabel => 'Aceptar';

  @override
  String get chatChooseTextToAddHint =>
      'Selecciona una parte del mensaje para enviarla al calendario o editala primero.';

  @override
  String get chatAttachmentAutoDownloadLabel =>
      'Descargar automáticamente los adjuntos';

  @override
  String get chatAttachmentAutoDownloadHintOn =>
      'Los adjuntos de este chat se descargaran automaticamente.';

  @override
  String get chatAttachmentAutoDownloadHintOff =>
      'Los adjuntos se bloquean hasta que los apruebes.';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 Archivo: $filename ($size)';
  }

  @override
  String get chatAttachmentFallbackLabel => 'Adjunto';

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
      'El adjunto supera el limite del servidor.';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return 'El adjunto supera el limite del servidor ($limit).';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label: \"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => 'No leídos';

  @override
  String get chatEmailEncryptionStatusLabel =>
      'Los correos están cifrados de extremo a extremo.';

  @override
  String get messageErrorServiceUnavailableTooltip =>
      'El servicio informo de un problema temporal.';

  @override
  String get messageErrorServiceUnavailable => 'Servicio no disponible';

  @override
  String get messageErrorServerNotFound => 'Servidor no encontrado';

  @override
  String get messageErrorServerTimeout => 'Tiempo de espera del servidor';

  @override
  String get messageErrorUnknown => 'Error desconocido';

  @override
  String get messageErrorNotEncryptedForDevice =>
      'No cifrado para este dispositivo';

  @override
  String get messageErrorMalformedKey => 'Clave de cifrado mal formada';

  @override
  String get messageErrorUnknownSignedPrekey => 'Prekey firmada desconocida';

  @override
  String get messageErrorNoDeviceSession => 'Sin sesion de dispositivo';

  @override
  String get messageErrorSkippingTooManyKeys =>
      'Se omitieron demasiadas claves';

  @override
  String get messageErrorInvalidHmac => 'HMAC invalido';

  @override
  String get messageErrorMalformedCiphertext => 'Cifrado mal formado';

  @override
  String get messageErrorNoKeyMaterial => 'Falta material de clave';

  @override
  String get messageErrorNoDecryptionKey => 'Falta clave de descifrado';

  @override
  String get messageErrorInvalidKex => 'Intercambio de claves invalido';

  @override
  String get messageErrorUnknownOmemo => 'Error OMEMO desconocido';

  @override
  String get messageErrorInvalidAffixElements => 'Elementos de afijo invalidos';

  @override
  String get messageErrorEmptyDeviceList => 'Lista de dispositivos vacia';

  @override
  String get messageErrorOmemoUnsupported => 'OMEMO no compatible';

  @override
  String get messageErrorEncryptionFailure => 'Fallo de cifrado';

  @override
  String get messageErrorInvalidEnvelope => 'Sobre invalido';

  @override
  String get messageErrorFileDownloadFailure =>
      'Fallo en la descarga del archivo';

  @override
  String get messageErrorFileUploadFailure => 'Fallo en la carga del archivo';

  @override
  String get messageErrorFileDecryptionFailure =>
      'Fallo al descifrar el archivo';

  @override
  String get messageErrorFileEncryptionFailure => 'Fallo al cifrar el archivo';

  @override
  String get messageErrorPlaintextFileInOmemo =>
      'Archivo en texto plano en mensaje OMEMO';

  @override
  String get chatEmailDeliveryFailed => 'Falló el correo';

  @override
  String get chatXmppDeliveryFailed => 'Falló XMPP';

  @override
  String get chatDeliveryKnownXmpp =>
      'Este contacto usa XMPP. Intenta enviar el mensaje por XMPP.';

  @override
  String get chatDeliveryTryXmpp =>
      'Si este contacto usa XMPP, intenta enviar el mensaje por XMPP.';

  @override
  String get chatDeliveryKnownEmail =>
      'Este contacto usa el correo electrónico. Intenta enviarle un correo.';

  @override
  String get chatDeliveryTryEmail =>
      'Si este contacto recibe correo en esta dirección, intenta enviarle un correo.';

  @override
  String get messageErrorEmailSendFailure => 'Fallo al enviar el correo';

  @override
  String get messageErrorEmailAttachmentTooLarge =>
      'Adjunto de correo demasiado grande';

  @override
  String get messageErrorEmailRecipientRejected =>
      'Destinatario de correo rechazado';

  @override
  String get messageErrorEmailAuthenticationFailed =>
      'Autenticacion de correo fallida';

  @override
  String get messageErrorEmailBounced => 'Correo rebotado';

  @override
  String get messageErrorEmailThrottled => 'Correo limitado';

  @override
  String get messageErrorNotDelivered => 'No entregado';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat no pudo publicar las claves de cifrado de este dispositivo. Vuelve a conectarte e inténtalo de nuevo.';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      'No hay dispositivos de cifrado utilizables publicados para este destinatario. Puede que tenga que abrir un cliente compatible con OMEMO.';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      'No se pudieron obtener las claves de cifrado del destinatario. Inténtalo de nuevo en breve.';

  @override
  String get messageErrorOmemoUntrustedDevice =>
      'El destinatario tiene un dispositivo de cifrado que no es de confianza.';

  @override
  String get messageErrorOmemoCompromisedDevice =>
      'El destinatario tiene un dispositivo marcado como comprometido.';

  @override
  String get chatEmailResendFailedDetails => 'No se pudo reenviar el correo.';

  @override
  String get authEnableXmppOrSmtp => 'Habilita XMPP o SMTP para continuar.';

  @override
  String get authUsernamePasswordMismatch =>
      'Introduce tu nombre de usuario y tu contraseña.';

  @override
  String get authStoredCredentialsOutdated =>
      'Las credenciales guardadas están desactualizadas. Inicia sesión manualmente.';

  @override
  String get authMissingDatabaseSecrets =>
      'Faltan secretos de la base de datos local para esta cuenta. Axichat no puede abrir tus chats existentes. Restaura la instalación original o restablece los datos locales para continuar.';

  @override
  String get authInvalidCredentials =>
      'Nombre de usuario o contraseña incorrectos';

  @override
  String get authGenericError => 'Error. Inténtalo de nuevo más tarde.';

  @override
  String get authConnectionUnavailable =>
      'No se pudo conectar. Comprueba tu conexión a Internet e inténtalo de nuevo.';

  @override
  String get authStorageLocked =>
      'El almacenamiento está bloqueado por otra instancia de Axichat. Cierra otras ventanas o procesos e inténtalo de nuevo.';

  @override
  String get authCredentialStorageUnavailable =>
      'El almacenamiento seguro de credenciales no está disponible. Reinicia Axichat para volver a intentarlo.';

  @override
  String get authLoginCredentialsStorageFailed =>
      'Este dispositivo no pudo guardar las credenciales de inicio de sesión. La próxima vez que abras la aplicación, es posible que tengas que iniciar sesión de nuevo.';

  @override
  String get authEmailServerUnreachable =>
      'No se pudo contactar con el servidor de correo. Inténtalo de nuevo.';

  @override
  String get authEmailSetupFailed =>
      'La configuración de correo falló. Inténtalo de nuevo.';

  @override
  String get authEmailPasswordMissing =>
      'Falta la contraseña de correo guardada. Inicia sesión manualmente.';

  @override
  String get authEmailAuthFailed =>
      'La autenticación de correo falló. Inicia sesión de nuevo.';

  @override
  String get signupContactAdmin =>
      'Se produjo un error durante el registro. Contacta con el administrador de tu servidor.';

  @override
  String get signupFailedTryAgain =>
      'No se pudo registrar, inténtalo de nuevo más tarde.';

  @override
  String get authPasswordMismatch => 'Las nuevas contraseñas no coinciden.';

  @override
  String get authPasswordChangeEmailNotReady =>
      'Conecta el correo antes de cambiar tu contraseña.';

  @override
  String get authPasswordChangeDisabled =>
      'Los cambios de contraseña están deshabilitados para esta cuenta.';

  @override
  String get authPasswordChangeRejected =>
      'La contraseña actual es incorrecta o la nueva contraseña no cumple los requisitos del servidor.';

  @override
  String get authPasswordChangeFailed =>
      'No se pudo cambiar la contraseña. Inténtalo de nuevo más tarde.';

  @override
  String get authPasswordChangeSuccess => 'Contraseña cambiada correctamente.';

  @override
  String get authPasswordChangeReconnectPending =>
      'Contraseña cambiada. El correo se está reconectando en segundo plano.';

  @override
  String get authPasswordIncorrect =>
      'Contraseña incorrecta. Inténtalo de nuevo.';

  @override
  String get authDeviceOnlyPasswordUnavailable =>
      'La contraseña gestionada por el dispositivo no está disponible en este dispositivo. No es posible recuperar la cuenta.';

  @override
  String get authAccountNotFound => 'No se encontró la cuenta.';

  @override
  String get authAccountAlreadyExists => 'La cuenta ya existe.';

  @override
  String get authAccountDeletionDisabled =>
      'La eliminación de cuenta está deshabilitada para esta cuenta.';

  @override
  String get authSelfHostedAccountDeletionNotice =>
      'Para eliminar esta cuenta alojada en un servidor propio, contacta con el administrador del servidor.';

  @override
  String get authAccountDeletionFailed =>
      'No se pudo eliminar la cuenta. Inténtalo de nuevo más tarde.';

  @override
  String get authDemoModeFailed =>
      'No se pudo iniciar el modo demo. Inténtalo de nuevo.';

  @override
  String authLoginBackoff(Object seconds) {
    return 'Demasiados intentos. Espera $seconds segundos antes de volver a intentarlo.';
  }

  @override
  String get signupAvatarCropTitle => 'Recortar y enfocar';

  @override
  String get signupAvatarCropHint =>
      'Solo el área dentro del círculo aparecerá en el avatar final.';

  @override
  String get xmppOperationPubSubBookmarksStart => 'Sincronizando marcadores...';

  @override
  String get xmppOperationPubSubBookmarksSuccess => 'Marcadores sincronizados';

  @override
  String get xmppOperationPubSubBookmarksFailure =>
      'Error al sincronizar marcadores';

  @override
  String get xmppOperationPubSubConversationsStart =>
      'Sincronizando lista de chats...';

  @override
  String get xmppOperationPubSubConversationsSuccess =>
      'Lista de chats sincronizada';

  @override
  String get xmppOperationPubSubConversationsFailure =>
      'Error al sincronizar la lista de chats';

  @override
  String get xmppOperationPubSubDraftsStart => 'Sincronizando borradores...';

  @override
  String get xmppOperationPubSubDraftsSuccess => 'Borradores sincronizados';

  @override
  String get xmppOperationPubSubDraftsFailure =>
      'Error al sincronizar borradores';

  @override
  String get xmppOperationDraftSaveStart => 'Guardando borrador...';

  @override
  String get xmppOperationDraftSaveSuccess => 'Borrador guardado';

  @override
  String get xmppOperationDraftSaveFailure => 'Error al guardar borrador';

  @override
  String get xmppOperationPubSubSpamStart => 'Sincronizando lista de spam...';

  @override
  String get xmppOperationPubSubSpamSuccess => 'Lista de spam sincronizada';

  @override
  String get xmppOperationPubSubSpamFailure =>
      'Error al sincronizar la lista de spam';

  @override
  String get xmppOperationPubSubEmailBlocklistStart =>
      'Sincronizando lista de bloqueo de correo...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess =>
      'Lista de bloqueo de correo sincronizada';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure =>
      'Error al sincronizar la lista de bloqueo de correo';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart =>
      'Sincronizando calendario...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess =>
      'Calendario sincronizado';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure =>
      'Error al sincronizar el calendario';

  @override
  String get xmppOperationPubSubAvatarMetadataStart =>
      'Sincronizando detalles del avatar...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess =>
      'Detalles del avatar sincronizados';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure =>
      'Error al sincronizar los detalles del avatar';

  @override
  String get xmppOperationPubSubFetchStart =>
      'Sincronizando actualizaciones de la cuenta...';

  @override
  String get xmppOperationPubSubFetchSuccess =>
      'Actualizaciones de la cuenta sincronizadas';

  @override
  String get xmppOperationPubSubFetchFailure =>
      'Error al sincronizar actualizaciones de la cuenta';

  @override
  String get xmppOperationMamLoginStart => 'Sincronizando mensajes...';

  @override
  String get xmppOperationMamLoginSuccess => 'Mensajes sincronizados';

  @override
  String get xmppOperationMamLoginFailure => 'Error al sincronizar mensajes';

  @override
  String get xmppOperationMamGlobalStart =>
      'Sincronizando historial completo...';

  @override
  String get xmppOperationMamGlobalSuccess => 'Historial sincronizado';

  @override
  String get xmppOperationMamGlobalFailure => 'Error al sincronizar historial';

  @override
  String get xmppOperationMamMucStart =>
      'Sincronizando historial de la sala...';

  @override
  String get xmppOperationMamMucSuccess => 'Historial de la sala sincronizado';

  @override
  String get xmppOperationMamMucFailure =>
      'Error al sincronizar el historial de la sala';

  @override
  String get xmppOperationMamFetchStart => 'Obteniendo mensajes archivados...';

  @override
  String get xmppOperationMamFetchSuccess => 'Archivo obtenido';

  @override
  String get xmppOperationMamFetchFailure => 'Error al obtener el archivo';

  @override
  String get xmppOperationMucCreateStart => 'Creando sala...';

  @override
  String get xmppOperationMucCreateSuccess => 'Sala creada';

  @override
  String get xmppOperationMucCreateFailure => 'Error al crear la sala';

  @override
  String get xmppOperationMucJoinStart => 'Uniéndose a la sala...';

  @override
  String get xmppOperationMucJoinSuccess => 'Sala unida';

  @override
  String get xmppOperationMucJoinFailure => 'Error al unirse a la sala';

  @override
  String get xmppOperationMucAvatarUpdateStart =>
      'Actualizando avatar de la sala...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess =>
      'Avatar de la sala actualizado';

  @override
  String get xmppOperationMucAvatarUpdateFailure =>
      'Error al actualizar el avatar de la sala';

  @override
  String get xmppOperationSelfAvatarPublishStart => 'Publicando avatar...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => 'Avatar publicado';

  @override
  String get xmppOperationSelfAvatarPublishFailure =>
      'Error al publicar el avatar';

  @override
  String get xmppOperationOmemoInitializationStart =>
      'Preparando el cifrado...';

  @override
  String get xmppOperationOmemoInitializationSuccess => 'Cifrado listo';

  @override
  String get xmppOperationOmemoInitializationFailure =>
      'Error al configurar el cifrado';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart =>
      'Actualizando el dispositivo de cifrado...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess =>
      'Dispositivo de cifrado actualizado';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure =>
      'Error al actualizar el dispositivo de cifrado';

  @override
  String get xmppOperationOmemoDeviceRefreshStart =>
      'Actualizando los dispositivos de cifrado...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess =>
      'Dispositivos de cifrado actualizados';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure =>
      'Error al actualizar los dispositivos de cifrado';

  @override
  String get xmppOperationOmemoSessionStart => 'Preparando la sesión segura...';

  @override
  String get xmppOperationOmemoSessionSuccess => 'Sesión segura lista';

  @override
  String get xmppOperationOmemoSessionFailure =>
      'Error al configurar la sesión segura';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label ($succeeded/$total)';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart =>
      'Rotando las preclaves de cifrado...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess =>
      'Preclaves de cifrado rotadas';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure =>
      'Error al rotar las preclaves de cifrado';

  @override
  String get chatCapabilityReadReceipts => 'Confirmaciones de lectura';

  @override
  String get chatCapabilityTypingIndicators => 'Indicadores de escritura';

  @override
  String get chatCapabilityMessageHistory => 'Historial de mensajes';

  @override
  String get chatCapabilityGroupChat => 'Chat de grupo';

  @override
  String get chatSettingsCapabilitiesTitle => 'Capacidades';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return 'Última comprobación: $timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => 'No se informó ninguna función';

  @override
  String get commonChange => 'Cambiar';

  @override
  String get commonRefresh => 'Actualizar';

  @override
  String get authForgotUsernameOrPassword =>
      '¿Olvidaste tu nombre de usuario o contraseña?';

  @override
  String get authAccountRepairRequired =>
      'La cuenta necesita reparación. Contacta con soporte o con el administrador de tu servidor.';

  @override
  String get authIdempotencyConflict =>
      'Esta solicitud ya no coincide con el intento anterior. Revisa el formulario e inténtalo de nuevo.';

  @override
  String get authRateLimited => 'Demasiados intentos. Inténtalo más tarde.';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat aún está bajo el radar, así que las cuentas de axi.im no se pueden crear en la app.';

  @override
  String get recoveryTitle => 'Recuperación de cuenta';

  @override
  String get recoverySettingsTitle => 'Recuperación de cuenta';

  @override
  String get recoverySettingsDescription =>
      'Revisa o cambia los métodos de recuperación de esta cuenta de axi.im.';

  @override
  String get recoverySettingsPasswordDescription =>
      'Introduce tu contraseña para gestionar la recuperación de la cuenta.';

  @override
  String get recoveryWelcomeTitle => 'Configurar recuperación de cuenta';

  @override
  String get recoveryWelcomeDescription =>
      'Añade un correo de recuperación o una app autenticadora para restablecer contraseñas.';

  @override
  String get recoveryAddEmailAction => 'Añadir correo de recuperación';

  @override
  String get recoveryAddTotpAction => 'Añadir app autenticadora';

  @override
  String get recoverySkipForNow => 'Omitir por ahora';

  @override
  String get recoveryChooseMethod => 'Elegir método de recuperación';

  @override
  String get recoveryEmailCodeAction => 'Código por correo';

  @override
  String get recoveryAuthenticatorCodeAction => 'Código de autenticador';

  @override
  String get recoveryUsernamePlaceholder => 'Usuario o dirección de axi.im';

  @override
  String get recoveryAxiAccountRequired => 'Introduce una cuenta de axi.im.';

  @override
  String get recoveryEmailPlaceholder => 'Correo de recuperación';

  @override
  String get recoveryEmailRequired => 'Introduce un correo de recuperación.';

  @override
  String recoveryCodeLabel(int length) {
    return 'Código de $length dígitos';
  }

  @override
  String get recoveryCodeRequired => 'Introduce el código.';

  @override
  String get recoveryCodeIncomplete => 'Introduce el código de 6 dígitos.';

  @override
  String get recoveryNeutralEmailSent =>
      'Si la cuenta y el correo de recuperación coinciden, se ha enviado un código. Revisa tu bandeja de entrada y la carpeta de spam.';

  @override
  String get recoveryAuthenticatorCodeHint =>
      'Introduce el código de tu app autenticadora.';

  @override
  String get recoveryNewPasswordHint =>
      'Elige una nueva contraseña para esta cuenta.';

  @override
  String get recoveryPasswordResetComplete =>
      'Contraseña restablecida. Puedes iniciar sesión con la nueva contraseña.';

  @override
  String get recoveryRestartRequired =>
      'Reinicia la recuperación de cuenta e inténtalo de nuevo.';

  @override
  String get recoveryInvalidCode => 'El código no es válido.';

  @override
  String get recoveryChallengeExpired =>
      'Ese código ha caducado. Reinicia este paso.';

  @override
  String get recoveryChallengeFailed =>
      'Demasiados códigos incorrectos. Reinicia este paso.';

  @override
  String get recoveryNotConfigured =>
      'La recuperación de cuenta no está configurada para esta cuenta.';

  @override
  String get recoveryGenericError =>
      'La recuperación de cuenta falló. Inténtalo de nuevo.';

  @override
  String get recoveryEmailTitle => 'Correo de recuperación';

  @override
  String get recoveryTotpTitle => 'App autenticadora';

  @override
  String get recoveryEnabled => 'Activado';

  @override
  String get recoveryNotSet => 'No configurado';

  @override
  String get recoveryEmailSetupCodeHint =>
      'Introduce el código enviado a tu correo de recuperación. Si no lo ves, revisa la carpeta de spam.';

  @override
  String get recoveryTotpSetupHint =>
      'Añade este secreto a tu app autenticadora y luego introduce el código de 6 dígitos.';

  @override
  String get recoveryTotpSetupStartHint =>
      'Genera un secreto de autenticador para esta cuenta y luego introduce el código de 6 dígitos de tu app.';

  @override
  String get recoveryCreateNewTotpAction => 'Crear nuevo';

  @override
  String get recoveryRemoveEmailTitle => 'Quitar correo de recuperación';

  @override
  String get recoveryRemoveTotpTitle => 'Quitar app autenticadora';

  @override
  String get recoveryRemoveConfirmMessage =>
      '¿Quitar este método de recuperación?';

  @override
  String get calendarSyncedReminderNoticeTitle =>
      'Alertas de recordatorio desactivadas';

  @override
  String get calendarSyncedReminderNoticeMessage =>
      'Permite las notificaciones para recibir recordatorios.';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      'Permite «Alarmas y recordatorios» para recibir avisos cuando Axichat esté cerrado.';

  @override
  String get calendarSyncedReminderEnableAction => 'Activar';

  @override
  String get calendarReminderLimitedTitle =>
      'Avisos de recordatorios limitados';

  @override
  String get calendarReminderCapacityMessage =>
      'Este dispositivo no admite todos los avisos. Abre Axichat con frecuencia para programar más a medida que se libere espacio.';

  @override
  String get calendarReminderAppOnlyMessage =>
      'Mantén Axichat abierto para recibir recordatorios en este dispositivo.';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      'Algunos avisos están en espera por falta de espacio. Mantén Axichat abierto para recibir recordatorios y programar los siguientes.';

  @override
  String get calendarReminderUnavailableMessage =>
      'Este dispositivo no pudo programar algunos recordatorios. Vuelve a abrir Axichat para intentarlo de nuevo.';

  @override
  String get calendarReminderBeforeStartLabel => 'Antes del inicio';

  @override
  String get calendarReminderBeforeDeadlineLabel => 'Antes del plazo';

  @override
  String get calendarReminderAtStartLabel => 'Al inicio';

  @override
  String get calendarReminderAtDeadlineLabel => 'Al vencer';

  @override
  String get calendarReminderAdvancedAlarms => 'Alarmas avanzadas';

  @override
  String get calendarReminderAdvancedAlarmsActive => 'Activo';

  @override
  String get calendarReminderAdvancedAlarmsApplied =>
      'Alarmas avanzadas aplicadas';

  @override
  String get calendarReminderNotificationsRequiredTitle =>
      'Los recordatorios necesitan notificaciones';

  @override
  String get calendarReminderNotificationsRequiredMessage =>
      'Activa las notificaciones para añadir recordatorios en este dispositivo.';

  @override
  String get calendarReminderOpenSettings => 'Abrir ajustes';

  @override
  String get calendarReminderMixedLabel => 'Mixto';

  @override
  String get calendarLinkGeoSectionTitle => 'Enlace y ubicación';

  @override
  String get calendarLinkHint => 'Enlace';

  @override
  String get calendarLatitudeHint => 'Latitud';

  @override
  String get calendarLongitudeHint => 'Longitud';

  @override
  String get calendarAvailabilityCardShareLabel => 'Disponibilidad';

  @override
  String get calendarAvailabilityCardShareSubtitle =>
      'Toca para ver libre/ocupado.';

  @override
  String get calendarAvailabilityViewerSourceLabel => 'Comparar con';

  @override
  String get calendarAvailabilityViewerPersonalLabel => 'Calendario personal';

  @override
  String get calendarAvailabilityViewerChatLabel => 'Calendario del chat';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return 'Calendario del chat: $label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint =>
      'Toca un horario común para solicitarlo.';

  @override
  String get calendarAvailabilityViewerTitleFallback => 'Libre/ocupado';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return 'Libre/ocupado de $owner';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return 'Ocupado: $owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => 'Común';

  @override
  String commonDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count semanas',
      one: '$count semana',
    );
    return '$_temp0';
  }

  @override
  String commonDurationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count días',
      one: '$count día',
    );
    return '$_temp0';
  }

  @override
  String get calendarCategoriesSectionTitle => 'Categorías';

  @override
  String get calendarCategoriesHint => 'Añadir categoría';

  @override
  String get calendarAttachmentsTitle => 'Adjuntos';

  @override
  String get calendarChecklistTitle => 'Lista de comprobación';

  @override
  String get calendarParticipantRoleChair => 'Preside';

  @override
  String get calendarParticipantRoleRequired => 'Obligatorio';

  @override
  String get calendarParticipantRoleOptional => 'Opcional';

  @override
  String get calendarParticipantRoleNonParticipant => 'No participante';

  @override
  String get calendarParticipantStatusNeedsAction => 'Necesita acción';

  @override
  String get calendarParticipantStatusAccepted => 'Aceptado';

  @override
  String get calendarParticipantStatusDeclined => 'Rechazado';

  @override
  String get calendarParticipantStatusTentative => 'Tentativo';

  @override
  String get calendarParticipantStatusDelegated => 'Delegado';

  @override
  String get calendarParticipantStatusCompleted => 'Completado';

  @override
  String get calendarParticipantStatusInProcess => 'En proceso';

  @override
  String get calendarInvitationStatusTitle => 'Estado de invitación';

  @override
  String get calendarInvitationMethodLabel => 'Método';

  @override
  String get calendarInvitationSequenceLabel => 'Secuencia';

  @override
  String get calendarInvitationRequestStatusLabel => 'Estado de solicitud';

  @override
  String get meetingRequestsTitle => 'Invitaciones a reuniones';

  @override
  String get meetingRequestsEmpty => 'No hay invitaciones a reuniones';

  @override
  String get meetingsTitle => 'Reuniones';

  @override
  String get meetingsEmpty => 'Aún no hay reuniones';

  @override
  String get meetingsNewAction => 'Nueva reunión';

  @override
  String get meetingsRequestsTab => 'Solicitudes';

  @override
  String get meetingsUpcomingTab => 'Próximas';

  @override
  String get meetingsHistoryTab => 'Historial';

  @override
  String get meetingsUpcomingEmpty => 'No hay próximas reuniones';

  @override
  String get meetingsHistoryEmpty => 'No hay historial de reuniones';

  @override
  String get meetingBasicsLabel => 'Aspectos básicos';

  @override
  String get meetingGuestsLabel => 'Invitados';

  @override
  String get meetingAccountRequired => 'Elige una cuenta de correo.';

  @override
  String get meetingGuestsRequired => 'Añade al menos un invitado.';

  @override
  String get meetingTimeZoneInvalid => 'Introduce una zona horaria válida.';

  @override
  String get meetingDateRangeInvalid =>
      'La hora de finalización debe ser posterior a la de inicio.';

  @override
  String get meetingRemovedRecipientsHelp =>
      'Estos invitados recibirán una cancelación cuando envíes esta actualización.';

  @override
  String get meetingPeopleLabel => 'Personas';

  @override
  String get meetingGuestRoleRequired =>
      'En Roles de invitados, elige Obligatorio u Opcional para cada invitado.';

  @override
  String get meetingGuestRolesLabel => 'Roles de invitados';

  @override
  String get meetingGuestAddressHint =>
      'Añadir cualquier dirección de correo electrónico';

  @override
  String get meetingRequestResponsesLabel => 'Pedir respuesta a los invitados';

  @override
  String get meetingTitleHint => 'Título de la reunión';

  @override
  String get meetingUntitledTitle => 'Reunión sin título';

  @override
  String get meetingAccountUnavailable =>
      'La cuenta de correo de esta reunión no está disponible.';

  @override
  String get meetingAllDayLabel => 'Todo el día';

  @override
  String get calendarTimeZoneSetting => 'Zona horaria del calendario';

  @override
  String get calendarUseDeviceTimeZone =>
      'Usar la zona horaria del dispositivo';

  @override
  String get calendarTimeZoneInvalidSlot =>
      'Esta hora no existe en la zona horaria seleccionada.';

  @override
  String get meetingTimeZoneLabel => 'Zona horaria';

  @override
  String get meetingTimeZoneSearchHint => 'Buscar ciudad o zona horaria';

  @override
  String get meetingLocationMissing => 'No se ha añadido una ubicación';

  @override
  String get meetingOpenLink => 'Abrir enlace de la reunión';

  @override
  String get meetingLocationFieldLabel => 'Ubicación';

  @override
  String get meetingUrlFieldLabel => 'Enlace de la reunión';

  @override
  String get meetingDescriptionFieldLabel => 'Descripción';

  @override
  String get meetingTypeTask => 'Tarea';

  @override
  String get meetingTypeMeeting => 'Reunión';

  @override
  String get meetingConvertAction => 'Crear reunión a partir de este elemento';

  @override
  String get meetingScheduleAgain => 'Volver a programar';

  @override
  String get meetingScheduleAgainInvalid =>
      'Esa hora no está disponible en esta fecha. Elige otra fecha.';

  @override
  String get meetingEditAction => 'Editar reunión';

  @override
  String get meetingRelayWarning =>
      'El correo fue retransmitido por otro remitente. La identidad de la respuesta proviene de la respuesta del calendario.';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return 'Las acciones de reuniones para $mailbox no están disponibles en este dispositivo.';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address aceptó';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address quizá asista';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address rechazó';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return 'Organizador: $address';
  }

  @override
  String meetingLocationLabel(String location) {
    return 'Ubicación: $location';
  }

  @override
  String get meetingAcceptAction => 'Aceptar';

  @override
  String get meetingRespondAction => 'Enviar respuesta';

  @override
  String get meetingTentativeAction => 'Provisional';

  @override
  String get meetingDeclineAction => 'Rechazar';

  @override
  String get meetingStatusDraft => 'Borrador';

  @override
  String get meetingStatusScheduled => 'Programada';

  @override
  String get meetingStatusPast => 'Pasada';

  @override
  String get meetingStatusNeedsAction => 'Requiere respuesta';

  @override
  String get meetingStatusAccepted => 'Aceptada';

  @override
  String get meetingStatusTentative => 'Provisional';

  @override
  String get meetingStatusDeclined => 'Rechazada';

  @override
  String get meetingStatusCancelled => 'Cancelada';

  @override
  String get meetingStatusInvalid => 'Invitación no válida';

  @override
  String meetingResponseSubject(String title) {
    return 'Re: $title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return 'Aceptada: $title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return 'Aceptada provisionalmente: $title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return 'Rechazada: $title';
  }

  @override
  String get meetingSendFailed =>
      'No se pudieron enviar algunos correos de la reunión. Comprueba los destinatarios e inténtalo de nuevo.';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return 'El asunto del correo de la reunión no debe superar $max $unit. Acorta el título de la reunión e inténtalo de nuevo.';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return 'La invitación a la reunión es demasiado grande (máximo $max $unit). Acorta los detalles e inténtalo de nuevo.';
  }

  @override
  String get meetingInvitationUnsupported =>
      'Esta invitación no se puede procesar de forma segura.';

  @override
  String get meetingUnavailable => 'Esta reunión ya no está disponible.';

  @override
  String get meetingViewOriginalEmail => 'Ver correo original';

  @override
  String get meetingOriginalEmailTitle => 'Correo original';

  @override
  String get meetingViewInChat => 'Ver en el chat';

  @override
  String get meetingSourceUnavailable =>
      'El mensaje original de la reunión no está disponible.';

  @override
  String get meetingEmailAwaitingSend =>
      'Esperando la confirmación del envío del correo.';

  @override
  String get meetingInvitationsUseEmail =>
      'Las invitaciones se envían por correo electrónico.';

  @override
  String get meetingSendInvitationAction => 'Enviar invitación';

  @override
  String meetingRequestSubject(String title) {
    return 'Invitación: $title';
  }

  @override
  String get meetingRequestComposerSubtitle =>
      'Enviar una solicitud de reunión por correo electrónico.';

  @override
  String get meetingEmailActionSubtitle =>
      'Se enviarán correos de cancelación a los invitados seleccionados.';

  @override
  String get meetingEmailMessageLabel => 'Mensaje de correo';

  @override
  String get meetingRemovedRecipientsLabel => 'Asistentes eliminados';

  @override
  String get meetingRequestSent =>
      'Correo de la reunión entregado para su envío.';

  @override
  String get meetingDetailsTitle => 'Detalles de la reunión';

  @override
  String meetingAttendeesLabel(String addresses) {
    return 'Asistentes: $addresses';
  }

  @override
  String get meetingSendUpdateAction => 'Enviar actualización';

  @override
  String get meetingCancelAction => 'Cancelar reunión';

  @override
  String meetingUpdateSubject(String title) {
    return 'Actualizada: $title';
  }

  @override
  String meetingUpdateBody(String title) {
    return 'Reunión actualizada: $title';
  }

  @override
  String get meetingRescheduleTitle => '¿Reprogramar reunión?';

  @override
  String meetingRescheduleMessage(String title) {
    return 'Esto actualizará $title y enviará un correo a cada invitado que aparece abajo.';
  }

  @override
  String get meetingRescheduleCurrentTime => 'Hora actual';

  @override
  String get meetingRescheduleNewTime => 'Nueva hora';

  @override
  String get meetingRescheduleAction => 'Reprogramar';

  @override
  String meetingCancelSubject(String title) {
    return 'Cancelada: $title';
  }

  @override
  String meetingCancelBody(String title) {
    return 'Reunión cancelada: $title';
  }

  @override
  String get meetingScheduleRequired =>
      'Programa el elemento antes de enviar una invitación a una reunión.';

  @override
  String get calendarMethodPublish => 'Publicar';

  @override
  String get calendarMethodRequest => 'Solicitar';

  @override
  String get calendarMethodReply => 'Responder';

  @override
  String get calendarMethodCancel => 'Cancelar';

  @override
  String get calendarMethodAdd => 'Añadir';

  @override
  String get calendarMethodRefresh => 'Actualizar';

  @override
  String get calendarMethodCounter => 'Contraoferta';

  @override
  String get calendarMethodDeclineCounter => 'Rechazar contraoferta';

  @override
  String get calendarIcsDiagnosticsTitle => 'Diagnóstico ICS';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => 'Metadatos';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle =>
      'Propiedades sin procesar';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle =>
      'Componentes sin procesar';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => 'Sin definir';

  @override
  String get calendarIcsDiagnosticsParametersLabel => 'Parámetros';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => 'Propiedades';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => 'Subcomponentes';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => 'Propiedad';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => 'Componente';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => 'Parámetro';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count propiedades',
      one: '$count propiedad',
    );
    return '$_temp0';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subcomponentes',
      one: '$count subcomponente',
    );
    return '$_temp0';
  }

  @override
  String get calendarRecurrenceFrequencyNever => 'Nunca';

  @override
  String get calendarRecurrenceFrequencyDaily => 'Diario';

  @override
  String get calendarRecurrenceFrequencyWeekdays => 'Días laborables';

  @override
  String get calendarRecurrenceFrequencyWeekly => 'Semanal';

  @override
  String get calendarRecurrenceFrequencyMonthly => 'Mensual';

  @override
  String get calendarRecurrenceFrequencyYearly => 'Anual';

  @override
  String get calendarRecurrenceIntervalDays => 'día(s)';

  @override
  String get calendarRecurrenceIntervalWeeks => 'semana(s)';

  @override
  String get calendarRecurrenceIntervalMonths => 'mes(es)';

  @override
  String get calendarRecurrenceIntervalYears => 'año(s)';

  @override
  String get calendarRecurrenceIntervalTimes => 'vez/veces';

  @override
  String get calendarRecurrenceRepeatEveryLabel => 'Repetir cada';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => 'Reglas avanzadas';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel =>
      'Reglas avanzadas aplicadas';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => 'Activo';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => 'Reglas de día';

  @override
  String get calendarRecurrenceWeekdayRulesHelper =>
      'Añade reglas como cada lunes o 1.º viernes.';

  @override
  String get calendarRecurrenceMonthsLabel => 'Meses';

  @override
  String get calendarRecurrenceMonthDaysLabel => 'Días del mes';

  @override
  String get calendarRecurrenceMonthDaysHint => 'p. ej. 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => 'Días del año';

  @override
  String get calendarRecurrenceYearDaysHint => 'p. ej. 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => 'Números de semana';

  @override
  String get calendarRecurrenceWeekNumbersHint => 'p. ej. 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => 'Posiciones';

  @override
  String get calendarRecurrenceSetPositionsHint => 'p. ej. 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => 'Fechas adicionales';

  @override
  String get calendarRecurrenceAdditionalDatesHint =>
      'Elige una fecha para añadir';

  @override
  String get calendarRecurrenceExcludedDatesLabel => 'Fechas excluidas';

  @override
  String get calendarRecurrenceExcludedDatesHint =>
      'Elige una fecha para excluir';

  @override
  String get calendarRecurrenceTimeFiltersLabel => 'Filtros de hora';

  @override
  String get calendarRecurrenceHoursLabel => 'Horas';

  @override
  String get calendarRecurrenceMinutesLabel => 'Minutos';

  @override
  String get calendarRecurrenceSecondsLabel => 'Segundos';

  @override
  String get calendarRecurrenceEndHeaderLabel => 'Fin';

  @override
  String get calendarRecurrenceEndModeNever => 'Nunca';

  @override
  String get calendarRecurrenceEndModeUntil => 'En fecha';

  @override
  String get calendarRecurrenceEndModeCount => 'Después de N repeticiones';

  @override
  String get calendarRecurrenceOccurrences => 'repeticiones';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '≈ $count repeticiones';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return 'Termina el $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => 'Cada';

  @override
  String get calendarRecurrenceOrdinalFirst => '1.º';

  @override
  String get calendarRecurrenceOrdinalSecond => '2.º';

  @override
  String get calendarRecurrenceOrdinalThird => '3.º';

  @override
  String get calendarRecurrenceOrdinalFourth => '4.º';

  @override
  String get calendarRecurrenceOrdinalFifth => '5.º';

  @override
  String get calendarRecurrenceOrdinalLast => 'Último';

  @override
  String get calendarRecurrenceOrdinalSecondLast => 'Penúltimo';

  @override
  String get calendarRecurrenceOrdinalThirdLast => 'Antepenúltimo';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '4.º desde el final';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '5.º desde el final';

  @override
  String get serviceAdvisoryIncidentTitle => 'Incidente del servicio axi.im';

  @override
  String get serviceAdvisoryMaintenanceTitle =>
      'Mantenimiento programado de axi.im';

  @override
  String get serviceAdvisoryIncidentLabel => 'Incidente del servicio';

  @override
  String get serviceAdvisoryMaintenanceLabel => 'Mantenimiento programado';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return 'Programado para $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return 'Activo hasta $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return 'Activo desde $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return 'Actualizado $time';
  }

  @override
  String get serviceAdvisoryViewStatus => 'Ver estado';

  @override
  String get serviceAdvisoryDismiss => 'Descartar aviso de estado';

  @override
  String get linkedXmppAccountsTitle => 'Cuentas XMPP vinculadas';

  @override
  String get linkedXmppAccountsDescription =>
      'Envía y recibe mensajes directos desde tus otras cuentas XMPP.';

  @override
  String get linkedXmppAccountsReplyNotice =>
      'Al elegir otra cuenta se abre su chat independiente con este contacto. Este chat conserva su cuenta original y su historial.';

  @override
  String get linkedXmppAccountsDeviceNotice =>
      'Conecta cada cuenta por separado en cada dispositivo que uses.';

  @override
  String get linkedXmppLoadOlderConversations =>
      'Cargar conversaciones anteriores';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      'Incluye los mensajes directos anteriores que enviaste y recibiste. Los archivos adjuntos no se descargan.';

  @override
  String get linkedXmppOlderConversationsExhausted =>
      'Se ha cargado todo el historial vinculado disponible.';

  @override
  String get linkedXmppAccountsEmpty => 'No hay cuentas XMPP vinculadas.';

  @override
  String get linkedXmppAddAccount => 'Vincular cuenta XMPP';

  @override
  String get linkedXmppEditAccount => 'Configuración de la cuenta vinculada';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint =>
      'Contraseña (déjala vacía para conservar la actual)';

  @override
  String get linkedXmppRememberPasswordLabel =>
      'Recordar esta contraseña en este dispositivo';

  @override
  String get linkedXmppRememberPasswordDescription =>
      'Si se desactiva, vuelve a introducir la contraseña después de cerrar sesión o reiniciar Axichat.';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      'Tu cuenta principal no se recuerda, así que esta contraseña solo se conserva hasta que cierres sesión o reinicies Axichat.';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat no pudo acceder, guardar o eliminar de forma segura una contraseña XMPP vinculada. Revisa el almacenamiento seguro del dispositivo antes de continuar.';

  @override
  String get linkedXmppAdvancedOptions => 'Opciones avanzadas del servidor';

  @override
  String get linkedXmppHostPlaceholder => 'Servidor XMPP (opcional)';

  @override
  String get linkedXmppEndpointSecurityLabel => 'Seguridad de la conexión';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => 'TLS directo';

  @override
  String get linkedXmppDiscoveryDescription =>
      'Deja vacíos los campos del servidor para usar la configuración DNS del dominio de la cuenta.';

  @override
  String get mucRoomBookmarkPending =>
      'Marcador de sala pendiente de sincronización';

  @override
  String get draftSyncProtectedContent =>
      'Guardado en este dispositivo para proteger la conversación';

  @override
  String get contactsSortAlphabetical => 'Alfabético';

  @override
  String get contactsSortRecentlyAdded => 'Añadidos recientemente';

  @override
  String get contactsSortRecentlyMessaged => 'Mensajes recientes';

  @override
  String get contactsSaveDestination => 'Guardar en';

  @override
  String get rosterRejectionUnconfirmed =>
      'No se pudo confirmar el rechazo. Inténtalo de nuevo.';

  @override
  String get contactsChooseRoster => 'Elige una lista de contactos';

  @override
  String get contactsRoomNotAllowed =>
      'No se pueden añadir chats de grupo como contactos.';

  @override
  String contactsRosterNameMismatch(String name) {
    return 'El servidor guardó el nombre «$name». Continúa para conservarlo y solicitar el estado de conexión.';
  }

  @override
  String get contactsRosterNameMissing =>
      'El servidor guardó el contacto sin nombre. Continúa para solicitar su estado de conexión.';

  @override
  String get contactsRosterAddIncomplete =>
      'Contacto guardado. Vuelve a intentar solicitar su estado de conexión.';

  @override
  String contactsAlreadyInRoster(String account) {
    return 'Ya está en la lista de contactos XMPP de $account.';
  }

  @override
  String get linkedXmppEnableAccount => 'Activar';

  @override
  String get linkedXmppDisableAccount => 'Desactivar cuenta';

  @override
  String get linkedXmppStatusDisabled => 'Desactivada';

  @override
  String get linkedXmppStatusPaused => 'En pausa en segundo plano';

  @override
  String get linkedXmppStatusNeedsPassword => 'Se necesita la contraseña';

  @override
  String get linkedXmppStatusEncryptionUnavailable =>
      'Conectado; OMEMO no disponible';

  @override
  String get linkedAccountCheckInternet =>
      'Comprueba tu conexión a Internet e inténtalo de nuevo.';

  @override
  String get linkedAccountReconnectPassword =>
      'Introduce tu contraseña para volver a conectarte.';

  @override
  String get linkedXmppStatusConnectionFailed => 'Error de conexión';

  @override
  String get linkedXmppMamUnsupportedError =>
      'La importación del archivo no está disponible porque el servidor de esta cuenta no admite archivos de mensajes XMPP (XEP-0313).';

  @override
  String get linkedXmppRemoveTitle => '¿Eliminar la cuenta vinculada?';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat dejará de conectarse a $account. Los mensajes importados permanecerán en tu historial.';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      'La cuenta se eliminó de Axichat, pero su dispositivo OMEMO no pudo eliminarse del servidor externo. Axichat reutilizará ese dispositivo si vuelves a vincular la cuenta e intentará eliminarlo de nuevo la próxima vez que quites la cuenta.';

  @override
  String get linkedXmppPrincipalAccountError =>
      'Vincula una cuenta distinta de tu cuenta principal de Axichat.';

  @override
  String get linkedAxiImAccountError =>
      'No puedes vincular una cuenta de @axi.im.';

  @override
  String get linkedXmppPortError => 'Introduce un puerto entre 1 y 65535.';

  @override
  String get linkedXmppServerFieldsError =>
      'Introduce tanto un servidor XMPP como un puerto, o deja ambos campos vacíos.';

  @override
  String get chatEncryptionTitle => 'Cifrado de mensajes';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => 'Texto sin cifrar';

  @override
  String get chatPlaintextConfirmation =>
      'Los mensajes nuevos de este chat se enviarán sin cifrado de extremo a extremo.';

  @override
  String get chatEncryptionDescription =>
      'OMEMO cifra el contenido de los mensajes y los archivos, pero es posible que los dispositivos nuevos no puedan descifrar mensajes archivados antiguos. Las reacciones y las invitaciones requieren dispositivos compatibles. Los servidores siguen viendo los indicadores de escritura, las confirmaciones de entrega y lectura, y los metadatos de enrutamiento.';

  @override
  String get chatEncryptionEnableAction => 'Cifrar mensajes';

  @override
  String get chatEncryptionDisableAction => 'Desactivar el cifrado';

  @override
  String get chatEncryptionLearnMore => 'Más información';

  @override
  String get chatEncryptionShowLess => 'Mostrar menos';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      'Este mensaje se cifró para otros dispositivos. Es normal que ocurra con mensajes antiguos al iniciar sesión en un dispositivo nuevo. Un dispositivo que lo recibió podría seguir mostrándolo. Reparar o desactivar el cifrado no permite descifrar este mensaje.';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      'Este dispositivo no tiene la clave necesaria para leer este mensaje. La reparación no puede recrear esa clave. Otro dispositivo que lo recibió podría conservar una copia legible.';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      'Este dispositivo no tiene la sesión de cifrado necesaria para leer este mensaje. Esto puede ocurrir después de reinstalar la aplicación o restablecer el cifrado. Otro dispositivo que lo recibió podría conservar una copia legible.';

  @override
  String get chatEncryptionRepairExplanation =>
      'La sesión de cifrado con el dispositivo emisor no pudo procesar este mensaje. La reparación establece una sesión nueva para mensajes futuros; no garantiza recuperar este mensaje. Es posible que el remitente deba enviarlo de nuevo.';

  @override
  String get chatEncryptionRecipientExplanation =>
      'No hay dispositivos de cifrado compatibles disponibles para este contacto. Puede que necesite abrir un cliente compatible con OMEMO heredado. Vuelve a intentarlo cuando sus dispositivos estén disponibles. Desactivar el cifrado afecta a los envíos futuros; no reenvía este mensaje.';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat no pudo obtener claves de cifrado utilizables para los dispositivos de este contacto. Puede que su cliente o servidor no esté disponible temporalmente. Inténtalo de nuevo tras reconectarte o cuando tu contacto abra su cliente.';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat no pudo publicar las claves de cifrado de este dispositivo en tu servidor. Tus contactos las necesitan para enviarte mensajes cifrados. Vuelve a conectarte e inténtalo de nuevo.';

  @override
  String get chatComposerEncryptedMessageHint => 'Enviar mensaje cifrado';

  @override
  String get chatComposerPlaintextMessageHint => 'Enviar mensaje sin cifrar';

  @override
  String chatReceivedThroughLabel(String address) {
    return 'Recibido mediante $address';
  }

  @override
  String chatSendingFromLabel(String address) {
    return 'Enviando desde $address';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => 'Recibido mediante';

  @override
  String get chatMessageDetailsSendingFromLabel => 'Enviado desde';

  @override
  String get chatsAllAccounts => 'Todas las cuentas';

  @override
  String get chatsFilterAccounts => 'Filtrar por cuenta';

  @override
  String chatsAccountLabel(String address) {
    return 'Cuenta: $address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      'Vuelve a conectar este buzón en Ajustes para enviar desde él, o continúa desde tu cuenta principal.';

  @override
  String get chatExternalMailboxUnavailable =>
      'Este buzón no está disponible en este dispositivo. Puedes continuar desde tu cuenta principal.';

  @override
  String get chatLinkedContinueFailed =>
      'No se pudo abrir el chat de la cuenta principal. Tu mensaje se ha conservado aquí. Vuelve a intentarlo.';

  @override
  String chatLinkedContinueAs(String address) {
    return 'Continuar como $address';
  }

  @override
  String get chatLinkedContinueDescription =>
      'Abre el chat independiente de la cuenta principal con este contacto. Este chat conserva su cuenta original y su historial.';

  @override
  String get chatLinkedRelatedHistory => 'Historial de cuentas vinculadas';

  @override
  String get chatLinkedViewHistory => 'Ver conversación';

  @override
  String get chatHistoryImage => 'Imagen';

  @override
  String get chatHistoryVideo => 'Vídeo';

  @override
  String get chatHistoryFile => 'Archivo';

  @override
  String chatLinkedUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mensajes vinculados sin leer',
      one: '1 mensaje vinculado sin leer',
    );
    return '$_temp0';
  }

  @override
  String get omemoFallbackBody =>
      'Te envié un mensaje cifrado con OMEMO, pero tu cliente no lo admite.';

  @override
  String get commonWorking => 'En curso';

  @override
  String get composerPendingRecipientRequired =>
      'Añade o borra el destinatario pendiente antes de continuar.';

  @override
  String get chatsUnreadOnly => 'Solo sin leer';

  @override
  String get chatsUnreadFilteredEmpty =>
      'Ninguna conversación sin leer coincide con estos filtros';

  @override
  String get focusRegionNavigation => 'Navegación';

  @override
  String get focusRegionList => 'Lista activa';

  @override
  String get focusRegionComposer => 'Redactor de mensajes';

  @override
  String get calendarMonthViewAllEvents => 'Ver todos los eventos';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date: $eventCount eventos, $meetingCount reuniones';
  }

  @override
  String get chatHistoryFirstUnread => 'Primero sin leer';

  @override
  String get chatHistoryLatest => 'Más reciente';

  @override
  String get chatHistoryLoadOlder => 'Cargar mensajes anteriores';

  @override
  String get chatHistoryWrite => 'Escribir un mensaje';

  @override
  String get chatHistoryEnterMessage => 'Leer mensaje';

  @override
  String get chatHistoryReturnToMessage => 'Volver al mensaje';

  @override
  String get chatHistoryTargetUnavailable =>
      'Este mensaje ya no está disponible.';

  @override
  String contactsRequestsAction(int count) {
    return 'Invitaciones de contacto XMPP ($count)';
  }

  @override
  String get contactsRequestsTitle => 'Invitaciones de contacto XMPP';

  @override
  String get rosterAcceptRequest => 'Aceptar';

  @override
  String get rosterRejectRequest => 'Rechazar';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return 'Aceptar solicitud de contacto de $jid';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return 'Rechazar solicitud de contacto de $jid';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return 'Tarea: $title, $date, $timeRange, $status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return 'Reunión: $title, $date, $timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return 'Evento de todo el día: $title, $date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return 'Reunión de todo el día: $title, $date';
  }

  @override
  String get commonPlay => 'Reproducir';

  @override
  String get commonPause => 'Pausar';

  @override
  String get authShowPassword => 'Mostrar contraseña';

  @override
  String get authHidePassword => 'Ocultar contraseña';

  @override
  String get debugDeleteStoredCredentials => 'Eliminar credenciales guardadas';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return 'Quitar de $name';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab y Mayús+Tab recorren los controles. F6 y Mayús+F6 recorren las áreas de la aplicación.';

  @override
  String get keyboardHelpCollections =>
      'Usa las flechas e Inicio/Fin dentro de listas y menús. Tab sale de la lista. Intro o Espacio activa una acción.';

  @override
  String get keyboardHelpReading =>
      'En el historial, Intro abre el contenido de un mensaje. Escape o Volver al mensaje regresa al resumen. Los campos de texto conservan sus teclas habituales de edición.';

  @override
  String get keyboardHelpSurfaces =>
      'Escape cierra el menú o diálogo más interno y vuelve al control que lo abrió. También están disponibles Atrás y Cerrar.';

  @override
  String get keyboardHelpRecipients =>
      'Acepta un destinatario con Intro, una sugerencia o Añadir. Tab nunca lo añade. Confirma o borra el texto de destinatario pendiente antes de enviar.';

  @override
  String get emailHtmlPreparing => 'Preparando mensaje…';

  @override
  String get emailHtmlPreparationFailed =>
      'No se pudo preparar el mensaje. Inténtalo de nuevo.';

  @override
  String get emailHtmlBudgetExceeded =>
      'Este mensaje es demasiado grande o complejo para mostrarse completo.';

  @override
  String get emailHtmlRowHeader => 'Encabezado de fila';

  @override
  String get recoveryCopySecret => 'Copiar secreto del autenticador';

  @override
  String get recoveryCopySetupUri =>
      'Copiar enlace de configuración del autenticador';

  @override
  String get avatarCropLeftLabel => 'Posición izquierda (píxeles)';

  @override
  String get avatarCropTopLabel => 'Posición superior (píxeles)';

  @override
  String get avatarCropSideLabel => 'Tamaño del cuadrado (píxeles)';

  @override
  String get avatarCropApply => 'Aplicar recorte';

  @override
  String get avatarCropReset => 'Centrar recorte';

  @override
  String get avatarCropInvalid =>
      'Introduce un recorte cuadrado dentro de los límites de la imagen.';

  @override
  String get attachmentPdfLoading => 'Cargando documento…';

  @override
  String get attachmentPdfOpenFailed => 'No se pudo abrir este documento.';

  @override
  String get attachmentPdfPasswordRequired =>
      'Introduce la contraseña del documento.';

  @override
  String get attachmentPdfPasswordIncorrect =>
      'No se aceptó la contraseña. Inténtalo de nuevo.';

  @override
  String get attachmentPdfPasswordLabel => 'Contraseña del documento';

  @override
  String get attachmentPdfUnlock => 'Desbloquear documento';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return 'Página $page de $pageCount';
  }

  @override
  String get attachmentPdfPreviousPage => 'Página anterior';

  @override
  String get attachmentPdfNextPage => 'Página siguiente';

  @override
  String get attachmentPdfShowText => 'Leer texto de la página';

  @override
  String get attachmentPdfShowDocument => 'Mostrar documento';

  @override
  String get attachmentPdfPageLoading => 'Cargando texto de la página…';

  @override
  String get attachmentPdfPageFailed =>
      'No se pudo leer el texto de esta página.';

  @override
  String get attachmentPdfImageOnly =>
      'Esta página no contiene texto extraíble. Puede contener una imagen o texto escaneado.';

  @override
  String get attachmentPdfEmpty => 'Este documento no tiene páginas.';

  @override
  String get attachmentPdfPageLinks => 'Enlaces de la página';

  @override
  String attachmentPdfGoToPage(int page) {
    return 'Ir a la página $page';
  }

  @override
  String get attachmentPdfTextTruncated =>
      'Solo se muestra el principio de esta página.';

  @override
  String get attachmentDownloadVideo => 'Descargar vídeo';

  @override
  String get attachmentPlayVideo => 'Reproducir vídeo';

  @override
  String get attachmentPauseVideo => 'Pausar vídeo';

  @override
  String get avatarApplyColor => 'Aplicar color';

  @override
  String get avatarColorCodeLabel => 'Código de color (AARRGGBB)';

  @override
  String get avatarColorCodeInvalid =>
      'Introduce 8 dígitos hexadecimales: alfa, rojo, verde, azul.';

  @override
  String get avatarColorPresetAccent => 'Acento';

  @override
  String get avatarColorPresetPrimary => 'Primario';

  @override
  String get avatarColorPresetSecondary => 'Secundario';

  @override
  String get avatarColorPresetCard => 'Tarjeta';

  @override
  String get avatarColorPresetBackground => 'Fondo';

  @override
  String get avatarColorPresetForeground => 'Primer plano atenuado';

  @override
  String get accessibilityMoveUp => 'Mover hacia arriba';

  @override
  String get accessibilityMoveDown => 'Mover hacia abajo';

  @override
  String get accessibilityMoveFirst => 'Mover al principio';

  @override
  String get accessibilityMoveLast => 'Mover al final';

  @override
  String get calendarSidebarWidth => 'Ancho de la barra lateral';

  @override
  String get calendarSidebarWidthNarrow => 'Estrecho';

  @override
  String get calendarSidebarWidthDefault => 'Predeterminado';

  @override
  String get calendarSidebarWidthWide => 'Ancho';

  @override
  String get calendarDayEventEditSeries => 'Editar serie';

  @override
  String get calendarDayEventSeriesScope =>
      'Los cambios se aplican a todas las repeticiones de esta serie.';

  @override
  String get calendarDayEventSaveSeries => 'Guardar serie';

  @override
  String get calendarDayEventDeleteSeries => 'Eliminar serie';

  @override
  String get calendarOccurrenceScopeTitle => 'Aplicar cambios de horario a';

  @override
  String get calendarOccurrenceScopeInstance => 'Esta instancia';

  @override
  String get calendarOccurrenceScopeFuture => 'Esta instancia y las futuras';

  @override
  String get calendarOccurrenceSeriesScope =>
      'El estado de finalización se aplica a esta instancia. El título, la descripción, la ubicación, la prioridad, la lista de verificación, la fecha límite, los recordatorios, la repetición y los demás detalles se aplican a toda la serie.';

  @override
  String get calendarTaskUnavailable =>
      'Esta tarea ya no está disponible. Cierra el editor y vuelve a seleccionarla.';

  @override
  String get calendarPasteTask => 'Pegar tarea…';

  @override
  String get attachmentZoomIn => 'Acercar';

  @override
  String get attachmentZoomOut => 'Alejar';

  @override
  String get attachmentFitImage => 'Ajustar imagen';

  @override
  String get attachmentEnterFullscreen => 'Entrar en pantalla completa';

  @override
  String get attachmentExitFullscreen => 'Salir de pantalla completa';

  @override
  String get attachmentAlreadyZoomedIn => 'Ya está al máximo de zoom';

  @override
  String get attachmentAlreadyZoomedOut => 'Ya está al mínimo de zoom';

  @override
  String get attachmentImageNavigationHint =>
      'Usa las flechas para desplazarte.';

  @override
  String get backgroundMessagingWaitingForNetwork => 'Esperando la red';

  @override
  String get backgroundMessagingPartiallyConnected =>
      'Algunas cuentas de mensajería están desconectadas';

  @override
  String get backgroundMessagingActionRequired =>
      'Abre Axichat para restaurar la mensajería';

  @override
  String get backgroundMessagingReconnecting => 'Reconectando…';

  @override
  String chatsThruAccount(String address) {
    return 'Vía: $address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return 'Vinculado a través de: $address';
  }

  @override
  String get calendarQuickAddTitle => 'Añadir rápido';

  @override
  String get calendarQuickAddMeeting => 'Añadir reunión rápidamente';

  @override
  String get profileConnectChatAccounts =>
      'Conectar cuentas de chat existentes';

  @override
  String get profileConnectEmailAccounts =>
      'Conectar cuentas de correo existentes';

  @override
  String get calendarLinkFormatHint =>
      'Incluye el esquema del enlace, por ejemplo https://example.com.';

  @override
  String get calendarLatitudeFormatHint => 'Grados decimales, de −90 a 90.';

  @override
  String get calendarLongitudeFormatHint => 'Grados decimales, de −180 a 180.';

  @override
  String get calendarCoordinatesInvalid =>
      'Introduce ambas coordenadas dentro de los rangos indicados.';

  @override
  String get meetingTimedLabel => 'Con horario';

  @override
  String get meetingWhenLabel => 'Cuándo';

  @override
  String get meetingWhereLabel => 'Lugar y acceso';

  @override
  String get meetingLocalAccountLabel => 'Tu cuenta';

  @override
  String get meetingAttendeesTitle => 'Asistentes';

  @override
  String get meetingYourResponseTitle => 'Responder a la invitación';

  @override
  String get meetingManageTitle => 'Gestionar reunión';

  @override
  String get meetingInvitationStatusLabel => 'Estado de la invitación';

  @override
  String get meetingDisplayedTimeZoneLabel => 'Zona horaria mostrada';

  @override
  String get meetingInvitationTimeZoneLabel => 'Zona horaria de la invitación';

  @override
  String get meetingFloatingTimeLabel => 'Hora flotante (sin zona horaria)';

  @override
  String get meetingPrivateAttendanceHint =>
      'Tu asistencia es privada. No se enviará ningún correo.';

  @override
  String get meetingOrganizerNotNotified =>
      'Asistencia guardada. No se ha notificado al organizador.';

  @override
  String get meetingAttendanceSaveFailed =>
      'No se pudo guardar tu asistencia. Inténtalo de nuevo.';

  @override
  String get meetingAttendanceTitle => 'Tu asistencia';

  @override
  String get meetingOrganizerTitle => 'Organizador';

  @override
  String get verificationAdvancedTitle => 'Cifrado avanzado';

  @override
  String get verificationCompareDescription =>
      'Marca un dispositivo como verificado solo si su huella coincide con la que comprobaste en persona o por un canal de confianza. Si verificas un dispositivo aquí, tendrás que aprobar en esta instalación las nuevas huellas de esa dirección.';

  @override
  String get verificationRefresh => 'Actualizar dispositivos';

  @override
  String get verificationOwnDevices => 'Tus dispositivos';

  @override
  String get verificationContactDevices => 'Dispositivos del contacto';

  @override
  String get verificationInactiveDevices => 'Dispositivos inactivos';

  @override
  String get verificationInactive => 'Inactivo';

  @override
  String get verificationNeedsReview => 'Requiere revisión';

  @override
  String get verificationAllowed => 'Permitido, sin verificar';

  @override
  String get verificationBlocked => 'Bloqueado';

  @override
  String get verificationCompromised => 'Comprometido';

  @override
  String get verificationMarkVerified => 'Marcar como verificado';

  @override
  String get verificationAllowUnverified => 'Permitir sin verificar';

  @override
  String get verificationBlock => 'Bloquear dispositivo';

  @override
  String get verificationRepair => 'Reparar cifrado';

  @override
  String get verificationKeyUnavailable =>
      'Clave de cifrado no disponible. Actualiza los dispositivos para volver a intentarlo.';

  @override
  String get verificationReviewNotice =>
      'Un nuevo dispositivo de cifrado requiere revisión';

  @override
  String get messageErrorOmemoSessionRepairRequired =>
      'No se pudo descifrar este mensaje.';

  @override
  String get verificationRepairDescription =>
      'La reparación restablece la sesión de cifrado de este dispositivo. No puede recuperar mensajes que nunca se cifraron para este dispositivo.';

  @override
  String get verificationRepairRequested => 'Reparación solicitada';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider (no disponible)';
  }

  @override
  String get emailProviderOther => 'Otro / dominio propio';

  @override
  String get linkedXmppCredentialsRejected =>
      'El servidor rechazó el inicio de sesión. Comprueba la dirección y la contraseña.';

  @override
  String get emailPresetMismatch =>
      'Elige el proveedor de este dominio u Otro / dominio personalizado.';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain no coincide con el proveedor $provider. Cambia la dirección o el proveedor.';
  }

  @override
  String get emailChooseProvider => 'Elige tu proveedor de correo';

  @override
  String get emailProviderHelpLink => 'Configuración y ayuda del proveedor';

  @override
  String get emailProviderGmailHelp =>
      'Usa una contraseña de aplicación con la verificación en dos pasos. Algunas cuentas administradas o con Protección Avanzada no permiten crearlas.';

  @override
  String get emailProviderFastmailHelp =>
      'Crea una contraseña de aplicación con acceso al correo. El plan Basic no incluye acceso IMAP/SMTP.';

  @override
  String get emailProviderAppPasswordHelp =>
      'Crea una contraseña para esta aplicación en los ajustes de seguridad de tu proveedor. Activa IMAP si es necesario. Consulta sus instrucciones sobre restricciones.';

  @override
  String get emailProviderEnableImapHelp =>
      'Activa IMAP y usa una contraseña de aplicación cuando sea necesaria. Comprueba los servidores de tu región en la guía del proveedor.';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP requiere mail.com Premium y debe activarse en los ajustes del buzón. Usa una contraseña de aplicación si se requiere.';

  @override
  String get emailProviderZohoHelp =>
      'Este ajuste usa los servidores de Zoho para cuentas personales de EE. UU. Para organizaciones u otras regiones, usa la configuración manual con los servidores indicados en Zoho Mail. Activa IMAP y comprueba tu plan.';

  @override
  String get emailProviderTelekomHelp =>
      'Usa la contraseña separada de Telekom para programas de correo, no la de acceso web.';

  @override
  String get emailProviderPasswordHelp =>
      'Usa las credenciales indicadas por tu proveedor. Con autenticación de dos factores puede requerirse una contraseña de aplicación. Comprueba el nombre de usuario para alias y dominios propios.';

  @override
  String get emailProviderMicrosoftUnsupported =>
      'Las conexiones directas con Outlook y Microsoft 365 aún no son compatibles. Puedes reenviar el correo entrante a tu dirección axi.im. El reenvío no sincroniza el buzón original.';

  @override
  String get emailProviderOtherHelp =>
      'Usa un proveedor que permita IMAP y SMTP con contraseña y TLS o STARTTLS. Abre Ajustes avanzados e introduce los servidores indicados por tu proveedor. La detección automática no está disponible.';

  @override
  String get emailSetupPreset => 'Ajustes del proveedor';

  @override
  String get emailSetupManual => 'Configuración manual';

  @override
  String get emailServerSettings => 'Ajustes del servidor';

  @override
  String get emailIncomingServer => 'Correo entrante (IMAP)';

  @override
  String get emailOutgoingServer => 'Correo saliente (SMTP)';

  @override
  String get emailServerHost => 'Nombre del servidor';

  @override
  String get emailServerPort => 'Puerto';

  @override
  String get emailServerUsername => 'Nombre de usuario';

  @override
  String get emailSameCredentials =>
      'Usar la contraseña de entrada para enviar correo';

  @override
  String get emailOutgoingPassword => 'Contraseña de correo saliente';

  @override
  String get emailAccountConfigured => 'Configurada';

  @override
  String get emailAccountConnecting => 'Conectando';

  @override
  String get emailAccountOffline => 'Sin conexión';

  @override
  String get emailAccountError => 'Error de conexión';

  @override
  String get emailSetupMissingOutgoingPassword =>
      'Introduce la contraseña del correo saliente en Ajustes avanzados.';

  @override
  String get emailSetupInvalidSettings =>
      'Abre Ajustes avanzados y revisa los servidores, puertos, modos de seguridad y nombres de usuario.';

  @override
  String get emailSetupNetworkError =>
      'No se pudo conectar al servidor. Comprueba la conexión y los ajustes e inténtalo de nuevo.';

  @override
  String get emailSetupTimeout =>
      'Se agotó el tiempo de conexión. Comprueba tu conexión a Internet y los ajustes del servidor e inténtalo de nuevo.';

  @override
  String get emailSetupCertificateError =>
      'No se pudo verificar la conexión segura. Comprueba el servidor y su certificado con tu proveedor.';

  @override
  String get emailSetupStorageError =>
      'No se pudieron guardar los ajustes. Comprueba el almacenamiento disponible e inténtalo de nuevo.';

  @override
  String get emailInitializationError =>
      'No se pudo abrir el almacenamiento de correo en este dispositivo. Reinicia Axichat e inténtalo de nuevo.';

  @override
  String get emailSetupBusy =>
      'Hay otra operación de cuenta en curso. Espera a que termine.';

  @override
  String get emailSetupRecoveryRequired =>
      'La operación de cuenta sigue en curso. Aún no se conoce el resultado. Espera antes de realizar otro cambio. Si persiste, reinicia Axichat y comprueba los ajustes de la cuenta.';

  @override
  String get emailAdvancedSettings => 'Ajustes avanzados';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return 'No se puede conectar con $provider para $address.';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return 'Hay un problema de conexión con $provider para $address.';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return 'Vuelve a iniciar sesión en $provider para $address en los ajustes de cuentas de correo.';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider ($address): $message';
  }

  @override
  String get shareIntentTextTooLong =>
      'El texto compartido es demasiado largo. Selecciona menos texto y vuelve a compartirlo.';

  @override
  String get shareIntentInvalidText =>
      'El texto compartido contiene caracteres no admitidos. Vuelve a compartirlo desde la aplicación original.';

  @override
  String shareIntentTooManyAttachments(int count) {
    return 'Puedes compartir hasta $count archivos adjuntos a la vez. Selecciona menos archivos e inténtalo de nuevo.';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      'No se pudieron leer uno o más archivos adjuntos compartidos. Vuelve a compartirlos desde la aplicación original.';

  @override
  String get shareIntentPreparationFailed =>
      'No se pudo abrir el contenido compartido. Intenta compartirlo de nuevo desde la aplicación original.';

  @override
  String get designPreviewTitle => 'Vista previa del diseño';

  @override
  String get designPreviewDescription =>
      'Compara la interfaz refinada con el diseño actual en este dispositivo.';

  @override
  String get designPreviewRefined => 'Interfaz refinada';

  @override
  String get chatAddSubject => 'Añadir asunto';

  @override
  String get chatHideSubject => 'Ocultar asunto';

  @override
  String get recoverySendCodeAction => 'Enviar código de recuperación';

  @override
  String get recoveryVerifyCodeAction => 'Verificar código';

  @override
  String get recoveryResetPasswordAction => 'Restablecer contraseña';

  @override
  String get attachmentVideoBack => 'Retroceder 10 segundos';

  @override
  String get attachmentVideoForward => 'Avanzar 10 segundos';

  @override
  String draftAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count archivos adjuntos',
      one: '1 archivo adjunto',
    );
    return '$_temp0';
  }

  @override
  String get toastExpand => 'Expandir notificación';

  @override
  String get toastCollapse => 'Contraer notificación';

  @override
  String toastStackPosition(int position, int count) {
    return '$position de $count';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return 'Se detuvo el cifrado porque una cuenta tiene más de $limit dispositivos registrados. El titular de la cuenta debe eliminar los dispositivos que ya no usa antes de que lo intentes de nuevo.';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut =>
      'Se agotó el tiempo para configurar el cifrado. Inténtalo de nuevo.';

  @override
  String get notificationsPermissionDescription =>
      'Permite las notificaciones de mensajes en este dispositivo.';

  @override
  String get notificationsRestartAcknowledgement => 'Entendido';

  @override
  String get meetingRequestResponsesDescription =>
      'Las invitaciones se envían en ambos casos.';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      'Estas son las preferencias predeterminadas de descarga de adjuntos. Cada chat puede usar otras.';

  @override
  String get attachmentCalendarShowSource =>
      'Mostrar código del calendario (.ics)';

  @override
  String get attachmentCalendarHideSource => 'Ocultar código del calendario';

  @override
  String get accountWebsitePlansAction => 'Ver planes';

  @override
  String get accountWebsiteBillingAction => 'Gestionar suscripción en la web';

  @override
  String get settingsAllowOfflineAccess =>
      'Permitir el inicio de sesión sin conexión';

  @override
  String get settingsAllowOfflineAccessDescription =>
      'Permite el inicio de sesión sin conexión solo en dispositivos de confianza.';

  @override
  String get settingsOfflineAccessRequiresRememberMe => 'Requiere Recordarme.';

  @override
  String get settingsOfflineAccessUnavailable =>
      'El inicio de sesión guardado no está disponible en este dispositivo.';

  @override
  String get chatsFavoriteAdded => 'Añadido a favoritos';

  @override
  String get chatsFavoriteRemoved => 'Eliminado de favoritos';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return 'Hora de la invitación: $time ($zone)';
  }

  @override
  String get unknownSenderTitle => 'Remitente desconocido';

  @override
  String get messageRequestsTitle => 'Remitentes desconocidos';

  @override
  String get messageRequestsEmpty => 'No hay remitentes desconocidos';

  @override
  String get messageRequestMoveToRequests => 'Mover a Remitentes desconocidos';

  @override
  String get messageRequestUpdateFailed =>
      'No se pudo actualizar esta solicitud de mensaje.';

  @override
  String get settingsUnknownSendersChats =>
      'Mostrar remitentes desconocidos en la bandeja de entrada';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return 'Si se desactiva, los mensajes van a $destination.';
  }

  @override
  String messageRequestsWithCount(int count) {
    return 'Remitentes desconocidos ($count)';
  }

  @override
  String get providerSpamNotSpam => 'No es spam';

  @override
  String get providerSpamPreview => 'Leer mensaje';

  @override
  String get providerSpamHide => 'Ocultar mensaje';

  @override
  String get providerSpamMoveQueued =>
      'Movimiento en cola. Esperando la sincronización del buzón.';

  @override
  String get providerSpamMoveFailed =>
      'El movimiento no pudo completarse durante la sincronización y sigue en cola.';

  @override
  String get providerSpamMoveUnavailable =>
      'Este correo o su carpeta de spam no está disponible. Vuelve a conectar el buzón en Ajustes e inténtalo de nuevo.';

  @override
  String get providerSpamMoveToSpam => 'Spam';

  @override
  String get spamSourceAxichat => 'Marcado como spam en Axichat';

  @override
  String get spamSourceProvider => 'En la carpeta de spam de tu proveedor';

  @override
  String get hostedAccessAllowed => 'Envío de correo externo habilitado';

  @override
  String get hostedAccessIncluded => 'El envío externo está incluido sin coste';

  @override
  String get hostedAccessRestricted =>
      'El envío de correo externo no está disponible para esta cuenta';

  @override
  String get hostedAccessUnknown =>
      'El permiso de envío aún no se ha confirmado';

  @override
  String get hostedAccessSelfHosted =>
      'Todas las funciones del cliente habilitadas';

  @override
  String get hostedAccessRefresh => 'Actualizar permiso';

  @override
  String get hostedAccessCredentialsRequired =>
      'Introduce la contraseña de tu cuenta axi.im para comprobar el permiso de envío. No se necesitan contraseñas de proveedores de correo externos.';

  @override
  String get hostedAccessAuthenticationFailed =>
      'No se aceptó la contraseña de la cuenta. Tu sesión de chat sigue abierta.';

  @override
  String get hostedAccessInvalidResponse =>
      'No se pudo comprobar el permiso de envío porque la respuesta de facturación no era válida. Intenta actualizarlo de nuevo.';

  @override
  String get hostedAccessBillingUnavailable =>
      'El servidor de Axichat no puede comprobar el permiso de envío en este momento.';

  @override
  String get hostedAccessRateLimited =>
      'Demasiadas comprobaciones de permisos. Espera antes de actualizar de nuevo.';

  @override
  String get hostedAccessTemporaryFailure =>
      'No se pudo comprobar el permiso de envío. Inténtalo de nuevo cuando haya conexión con Axichat.';

  @override
  String get hostedAccessSyncPending =>
      'El proveedor de facturación aún no ha terminado de actualizar esta cuenta. Volveremos a comprobarlo en breve.';

  @override
  String get hostedAccessMailPassword => 'Contraseña del correo axi.im';

  @override
  String get hostedAccessXmppPassword =>
      'Contraseña del chat axi.im (solo si es distinta)';

  @override
  String get chatActionReplyAll => 'Responder a todos';

  @override
  String get chatReplyAllUnavailable =>
      'No se pudieron leer los destinatarios de la respuesta. Inténtalo de nuevo cuando esté disponible el correo original.';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      'Eliminar tu cuenta de Axichat no cancela una suscripción independiente de Stripe. Gestiona esa suscripción por separado en el sitio web. No es necesario que la facturación esté disponible para eliminar la cuenta.';

  @override
  String get unknownSendersViewAll => 'Ver todos';

  @override
  String get unknownSendersDescription =>
      'Revisa las conversaciones antes de moverlas a la bandeja de entrada.';

  @override
  String get searchNoMatches => 'No se encontraron resultados.';

  @override
  String get chatMarkSenderSpam => 'Marcar remitente como spam';

  @override
  String get unknownSenderPrivacy =>
      'Para aceptar, mueve la conversación a la bandeja de entrada o responde. Se aplica tu configuración de privacidad.';

  @override
  String get emailReaderContentUnavailable =>
      'El correo original no está disponible en este dispositivo. Vuelve a conectar este buzón o abre el correo en tu proveedor.';

  @override
  String get emailReaderDownloadRequired =>
      'Descarga el correo para leer su contenido.';

  @override
  String get searchClear => 'Borrar búsqueda';

  @override
  String get checkSendingAccess => 'Comprobar envío de correo';

  @override
  String get manageSendingAccess => 'Envío de correo';

  @override
  String get unknownSenderReplyNotice =>
      'Responder también mueve esta conversación a la bandeja de entrada.';

  @override
  String get spamNotSpamAxichat => 'No es spam en Axichat';

  @override
  String get spamRestoreAxichatDescription =>
      'Deja de filtrar este remitente en tu cuenta principal. El spam del proveedor no cambia.';

  @override
  String get spamFilterSenderDescription =>
      'Filtra este remitente para tu cuenta principal en Axichat. No cambia las carpetas del proveedor.';

  @override
  String get commonActionInProgress => 'Espera a que termine la acción actual.';

  @override
  String get commonActionUnavailable => 'Esta acción no está disponible ahora.';

  @override
  String get chatNavigationFailed =>
      'No se pudo cambiar de chat. Inténtalo de nuevo.';

  @override
  String get emailAddressedTo => 'Dirigido a';

  @override
  String emailAddressedToValue(String address) {
    return 'Dirigido a: $address';
  }

  @override
  String get emailRecipientSearchPlaceholder =>
      'Correo electrónico o +etiqueta';

  @override
  String emailRecipientFindExact(String address) {
    return 'Buscar mensajes dirigidos a $address';
  }

  @override
  String get emailRecipientNoSuggestions =>
      'No hay direcciones coincidentes en el correo descargado. Introduce una dirección completa para buscar.';

  @override
  String get emailRecipientRules => 'Reglas';

  @override
  String get emailRecipientRuleCreate => 'Crear regla de carpeta…';

  @override
  String get emailRecipientRuleEdit => 'Editar regla de carpeta';

  @override
  String get emailRecipientRuleScope =>
      'Los correos entrantes que coincidan aparecen en esta carpeta y permanecen en sus conversaciones.';

  @override
  String get emailRecipientRulesEmpty => 'Aún no hay reglas de carpeta.';

  @override
  String emailRecipientRuleDestination(String folder) {
    return 'Carpeta: $folder';
  }

  @override
  String get emailRecipientRuleDisabled => 'Desactivada';

  @override
  String get emailRecipientMailboxUnavailable =>
      'El buzón receptor ya no está configurado.';

  @override
  String get emailRecipientMailbox => 'Buzón receptor';

  @override
  String get emailRecipientMailboxChoose => 'Elige un buzón';

  @override
  String get emailRecipientExactAddress =>
      'Dirección completa del destinatario';

  @override
  String get emailRecipientFolderChoose => 'Elige una carpeta';

  @override
  String get emailRecipientRuleEnabled => 'Activada';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return 'Mostrar el correo que coincide con $address en $folder.';
  }

  @override
  String get emailRecipientRuleSaveFailed =>
      'No se pudo guardar la regla. Comprueba la dirección, el buzón y la carpeta e inténtalo de nuevo.';

  @override
  String get emailRecipientFolderUnavailable => 'Carpeta no disponible';

  @override
  String get emailRecipientFindMessages => 'Buscar mensajes';

  @override
  String get emailRecipientTo => 'Para';

  @override
  String get emailFolderRuleHeader => 'Campo de dirección';

  @override
  String get emailRecipientRuleAddress => 'Para o Cc';

  @override
  String get emailRecipientCc => 'Cc';

  @override
  String get folderLoadMore => 'Cargar más';

  @override
  String get folderLoadMessagesFailed =>
      'No se pudieron cargar los mensajes. Inténtalo de nuevo.';

  @override
  String get chatPinRetention => 'Los mensajes fijados duran 31 días';

  @override
  String get draftHistoryLoading => 'Cargando borradores anteriores…';

  @override
  String get draftHistoryLoadMore => 'Cargar más borradores';

  @override
  String get draftHistoryRetry => 'Volver a cargar borradores anteriores';

  @override
  String get draftSentStatusNotSynced =>
      'No se pudo sincronizar el estado de envío';

  @override
  String get folderLoadingMore => 'Cargando más mensajes…';

  @override
  String get folderSearchOlder => 'Buscar en mensajes anteriores';

  @override
  String get chatMessageNoTextPreview => 'Sin vista previa de texto';

  @override
  String get historyEmailTitle => 'Historial de correo';

  @override
  String get historyOlderAvailable => 'Hay más historial disponible';

  @override
  String get historyOlderExhausted => 'No quedan mensajes anteriores';

  @override
  String get historyOlderUnknown => 'Se desconoce cuánto historial queda';

  @override
  String get historyCheckingEmail => 'Comprobando el historial de correo';

  @override
  String get historyImportingEmail => 'Importando correo';

  @override
  String get emailSentAs => 'Enviado como';

  @override
  String get emailRecipientRuleNoMailbox =>
      'Conecta una cuenta de correo para crear una regla.';

  @override
  String get emailRecipientRuleConditions =>
      'Rellena uno o ambos campos. Debe coincidir al menos una dirección de cada campo rellenado.';

  @override
  String get emailRecipientRuleRequired => 'Obligatorio';

  @override
  String get emailRecipientRuleAddressHint => 'Correo o etiqueta';

  @override
  String get emailRecipientRuleExampleTag => 'compras';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+compras@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return 'Escribe $tag o +$tag para filtrar por $example.';
  }
}
