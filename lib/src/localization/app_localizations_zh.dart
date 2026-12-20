// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get emailSenderImagePreferenceSaveFailed => '无法保存此发件人的图片显示偏好。';

  @override
  String get syncedSettingOffline => '请重新连接此账号以更改此设置。';

  @override
  String get syncedContactOffline => '请重新连接此账号以更改联系人。';

  @override
  String get emailExternalImagesHidden => '外部图片已隐藏';

  @override
  String get emailShowImagesOnce => '仅显示一次';

  @override
  String get emailAlwaysShowSenderImages => '始终显示此发件人的图片';

  @override
  String get attachmentUseDefaults => '使用默认设置';

  @override
  String get attachmentDocumentsLabel => '文档';

  @override
  String get attachmentArchivesLabel => '压缩包';

  @override
  String attachmentDefaultTypes(String types) {
    return '默认文件类型：$types';
  }

  @override
  String get attachmentNoAutoDownloads => '不自动下载';

  @override
  String get attachmentRequestRestriction => '将此对话移至收件箱即可下载附件。';

  @override
  String get attachmentSpamRestriction => '垃圾邮件中的附件不可用。';

  @override
  String get attachmentBlockRestriction => '取消屏蔽此会话以下载附件。';

  @override
  String get attachmentImagesInChatsHint => '自动下载收件箱中的图片，包括新发件人发送的图片。';

  @override
  String get recipientProtocolConflict => '请先移除此收件人，再选择其他发送方式。';

  @override
  String get recipientsPreferEmail => '优先使用电子邮件';

  @override
  String get recipientsPreferXmpp => '优先使用 XMPP';

  @override
  String get recipientProtocolFixed => '此对话已使用其他发送方式。';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return '无法通过 $protocol 屏蔽 $address。';
  }

  @override
  String get blocklistBlockOn => '在哪个账号屏蔽';

  @override
  String get blocklistOwnXmppAddress => '无法在此账户中屏蔽自己的 XMPP 地址。';

  @override
  String get blocklistAllMyAccounts => '我的所有账号';

  @override
  String get blocklistAddresses => '地址';

  @override
  String get historySentLabel => '已发送';

  @override
  String historyChecked(int n) {
    return '已检查 $n 条';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '已检查 $n/$total 条';
  }

  @override
  String get historyProviderSentFolder => '提供商标记的已发送文件夹';

  @override
  String get historyFolderListHelp => '这里列出哪些文件夹？';

  @override
  String get historyCountHelp => '为什么数量不同？';

  @override
  String get historySkippedHelp => '这些邮件未加入对话。可能是内容无法读取、地址无法匹配到对话，或发件地址需要确认。';

  @override
  String historyStoredCount(int n) {
    return '此设备上有 $n 条消息';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return '当前已发送文件夹：$folder';
  }

  @override
  String get historyUseFolder => '使用此文件夹';

  @override
  String get historyFolderOptions =>
      '收件箱会单独导入。列表显示可读取的其他文件夹，但不包括标记为废纸篓、垃圾邮件、草稿、所有邮件或已加星标的文件夹。其他文件夹仍保留在服务器上。';

  @override
  String get historyXmppCheckedHelp => '存档中还可能有回执、聊天更新和此设备上已有的消息。';

  @override
  String get historyEmailCheckedHelp => '此设备上已有的消息不会重复导入。';

  @override
  String historyImportedTotal(int n) {
    return '已导入 $n';
  }

  @override
  String get historySyncFailed => '历史记录同步失败';

  @override
  String get historyRetry => '重试导入历史记录';

  @override
  String get historyInboxLabel => '收件箱';

  @override
  String get historyNoSentFolder => '已发送文件夹不可用';

  @override
  String get historyReviewAliases => '检查别名';

  @override
  String get historySelectSentFolder => '选择已发送文件夹';

  @override
  String get historySentUnavailable => '没有可供导入的已发送邮件文件夹。';

  @override
  String historyConfirmAlias(String address) {
    return '在此邮箱的历史记录中将 $address 用作别名';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return '域名 $domain 已被屏蔽。请在“设置 → 屏蔽列表”中管理此规则。';
  }

  @override
  String get blocklistManage => '管理屏蔽';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return '已移除对 $address 的屏蔽（$scope）。';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return '已移除对 $address 的屏蔽（$scope）。仍在以下账户中屏蔽此发件人：$remaining。';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => '邮件列表';

  @override
  String get homeTabNew => '新消息';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return '适用于 $mailbox。';
  }

  @override
  String get emailGlobalBlockManagement => '所有邮箱都已屏蔽此发件人。请前往设置 → 屏蔽列表管理此规则。';

  @override
  String get blocklistChooseTarget => '选择要在哪个账户屏蔽';

  @override
  String get blocklistSaveFailed => '服务器已应用更改，但无法在此设备上保存屏蔽列表。';

  @override
  String get emailBlockAllAccountsDescription => '适用于 Axichat 中所有邮箱账户的此发件人。';

  @override
  String get emailBlockRuleChanged => '已保存的屏蔽设置已更改。';

  @override
  String get emailBlockProjectionPending => '已在 Axichat 中保存。邮箱更改正在等待同步。';

  @override
  String get spamSourceProviderShort => '服务商垃圾邮件';

  @override
  String get spamSourceAxichatShort => 'Axichat 垃圾邮件规则';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count 个发件账号';
  }

  @override
  String get draftSendingAccountUnselected => '未选择发件账号';

  @override
  String get senderNotSaved => '不在你的联系人中';

  @override
  String get senderSaved => '已保存到联系人';

  @override
  String get senderInChats => '在收件箱中';

  @override
  String get senderActionUnavailable => '此账户无法使用此操作。';

  @override
  String get senderContactRequired => '请先移除此联系人，再将对话移至未知发件人。';

  @override
  String get senderContactUpdateFailed => '无法更新此联系人。';

  @override
  String get providerSpamMovedToInbox => '已移至邮箱的收件箱。';

  @override
  String get providerSpamMovedToSpam => '已移至邮箱的垃圾邮件文件夹。';

  @override
  String get spamProviderStillFiltered => '此对话仍被 Axichat 过滤。';

  @override
  String messageRequestsSummary(int conversations, int unread) {
    return '$conversations 个对话 · $unread 条未读消息';
  }

  @override
  String get chatAxichatInviteAddCompact => '添加 Axichat 邀请';

  @override
  String get conversationAccountXmppOnly => '仅 XMPP';

  @override
  String get recipientTransportsMixed => '混合';

  @override
  String get recipientModeConflict => '请先移动或移除另一栏中的收件人。';

  @override
  String recipientMoveToTransport(String transport) {
    return '移至 $transport';
  }

  @override
  String get noSendingAccountForRecipients => '没有账户可以联系所有收件人。';

  @override
  String get conversationAccountEmailOnly => '仅电子邮件';

  @override
  String get conversationAccountMixedTransports => '不支持混合收件人';

  @override
  String get conversationAccountDisabled => '已在设置中停用';

  @override
  String get conversationAccountSignInRequired => '请重新登录';

  @override
  String get conversationAccountAccessUnknown => '无法确认邮件发送权限';

  @override
  String get conversationAccountPlanRestricted => '外部发送权限不可用';

  @override
  String get conversationAccountCurrent => '当前';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return '从聊天列表中移除 $chatTitle？除非你同时选择删除消息，否则消息将保留。';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '从聊天列表中移除 # 个聊天？除非你同时选择删除消息，否则消息将保留。',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => '发送权限';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => '暂不可用';

  @override
  String get settingsSubscriptionManagement => '请前往 axi.chat 管理订阅。';

  @override
  String get chatSettingsChattingWith => '聊天对象';

  @override
  String get chatSettingsSendingFrom => '发送账户';

  @override
  String get linkedAccountsPushNotice => '已连接账户的通知取决于此设备检查新消息。';

  @override
  String get meetingConferenceLabel => '在线参与';

  @override
  String get meetingConferenceLinkLabel => '视频或通话链接';

  @override
  String get meetingJoinConference => '加入会议';

  @override
  String get meetingDialInLabel => '电话接入';

  @override
  String get meetingEventPageLabel => '活动页面';

  @override
  String get meetingConferenceInvalid => '请输入完整且有效的通话链接。';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return '仅从此设备删除 $chatTitle 及其消息？';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '仅从此设备删除 # 个聊天及其消息？',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => '已隐藏已完成的任务。';

  @override
  String get calendarCompletedTasksShown => '已显示已完成的任务。';

  @override
  String get calendarNothingToUndo => '没有可撤销的更改。';

  @override
  String get calendarNothingToRedo => '没有可重做的更改。';

  @override
  String get calendarAlreadyOnToday => '日历已显示今天。';

  @override
  String get chatDeleteForMe => '从此设备删除';

  @override
  String get chatDeleteForMeConfirm => '从此设备删除这条消息？其他设备上仍会保留。';

  @override
  String get chatDeleteEmail => '删除邮件';

  @override
  String get chatMailboxDeletionUnavailable => '无法确定此邮件在邮箱中的副本。';

  @override
  String get chatDeleteEmailConfirm => '从此设备和邮箱中删除这封邮件？其他设备上已下载的副本可能仍会保留。';

  @override
  String get chatDeletionSuccess => '消息已删除。';

  @override
  String get chatDeletionFailed => '无法删除消息，请重试。';

  @override
  String get notificationChannelTransfers => '传输';

  @override
  String get calendarPriorityLabel => '优先级';

  @override
  String get keyboardShortcutNextControl => '下一个控件';

  @override
  String get keyboardShortcutPreviousControl => '上一个控件';

  @override
  String get keyboardShortcutNextRegion => '下一个区域';

  @override
  String get keyboardShortcutPreviousRegion => '上一个区域';

  @override
  String get keyboardShortcutMoveWithinList => '在列表和菜单中导航';

  @override
  String get keyboardShortcutCloseSurface => '关闭菜单或对话框';

  @override
  String get keyboardShortcutAddRecipient => '添加收件人';

  @override
  String get chatAxichatInviteAction => '邀请使用 Axichat';

  @override
  String get chatAxichatInvitePrompt => '邀请使用 Axichat';

  @override
  String get chatAxichatInviteAdd => '添加邀请文字';

  @override
  String get chatAxichatInviteDismiss => '关闭邀请提示';

  @override
  String chatAxichatInviteBody(String url) {
    return '在 Axichat 上联系我：$url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed => '无法更新你的邀请偏好设置。请重试。';

  @override
  String get calendarReminderInactiveStart => '设置开始时间后才会生效。';

  @override
  String get calendarReminderInactiveDeadline => '设置截止时间后才会生效。';

  @override
  String get calendarReminderSelectionInactive => '未设置相应开始时间或截止时间的任务，其提醒暂不生效。';

  @override
  String get meetingLocalRemindersTitle => '你的提醒';

  @override
  String get meetingReminderSaveFailed => '无法保存提醒设置。请重试。';

  @override
  String get meetingEndedReadOnly => '会议已结束，无法再更改。';

  @override
  String get meetingReminderNotSaved => '会议结束前未能保存你对提醒的更改。';

  @override
  String get meetingReviewOutdated => '会议在你确认期间发生了变化。发送前请重新确认。';

  @override
  String get meetingPreviousSendCompleted => '上次邮件已提交发送';

  @override
  String get meetingPreviousSendFailed => '上次发送：失败';

  @override
  String get meetingPreviousSendNotAttempted => '上次发送：未尝试';

  @override
  String get meetingFloatingTimeZoneHint => '留空表示浮动时间（无时区）。';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => '文件';

  @override
  String get desktopMenuEdit => '编辑';

  @override
  String get desktopMenuView => '显示';

  @override
  String get desktopMenuWindow => '窗口';

  @override
  String get desktopMenuSettings => '设置…';

  @override
  String get commonUndo => '撤销';

  @override
  String get commonRedo => '重做';

  @override
  String get homeTabChats => '聊天';

  @override
  String get homeTabContacts => '联系人';

  @override
  String get homeBottomNavHome => '主页';

  @override
  String get homeTabDrafts => '草稿';

  @override
  String get homeTabFolders => '文件夹';

  @override
  String get homeTabImportant => '重要';

  @override
  String get homeTabSpam => '垃圾邮件';

  @override
  String get homeTabBlocked => '已屏蔽';

  @override
  String get homeFoldersCustomComingSoon => '自定义文件夹即将推出';

  @override
  String get folderPickerTitle => '添加到文件夹';

  @override
  String get folderPickerEmpty => '创建文件夹来保存此消息。';

  @override
  String get folderPickerAddFailed => '无法将此消息添加到文件夹。';

  @override
  String get folderPickerUpdateFailed => '无法更新此文件夹。';

  @override
  String get folderPickerRuleDerived => '由联系人规则应用';

  @override
  String get folderSystemReceipts => '收据';

  @override
  String get folderSystemMarketing => '营销';

  @override
  String get folderSystemNewsletters => '新闻通讯';

  @override
  String get folderCreateTitle => '新建文件夹';

  @override
  String get folderCreateAction => '创建';

  @override
  String get folderCreateAndAddAction => '创建并添加';

  @override
  String get folderCreateFailed => '无法创建此文件夹。';

  @override
  String get folderNameLabel => '文件夹名称';

  @override
  String get folderNameEmptyError => '输入文件夹名称。';

  @override
  String get folderNameReservedError => '该文件夹名称已保留。';

  @override
  String get folderNameDuplicateError => '已存在同名文件夹。';

  @override
  String get folderNameTooLongError => '文件夹名称必须不超过 128 字节。';

  @override
  String get folderMessagesEmpty => '此文件夹中还没有消息';

  @override
  String get folderRemoveMessage => '从文件夹移除';

  @override
  String get folderRemoveMessageFailed => '无法从文件夹移除此消息。';

  @override
  String get contactFolderRuleAction => '将传入项目归档到...';

  @override
  String get contactFolderRuleMessagesAction => '将传入消息归档到...';

  @override
  String get contactFolderRuleEmailsAction => '将传入邮件归档到...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction => '将传入消息和邮件归档到...';

  @override
  String get contactFolderRuleTitle => '将传入项目归档到文件夹';

  @override
  String get contactFolderRuleMessagesTitle => '将传入消息归档到文件夹';

  @override
  String get contactFolderRuleEmailsTitle => '将传入邮件归档到文件夹';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle => '将传入消息和邮件归档到文件夹';

  @override
  String get contactFolderRuleClear => '清除规则';

  @override
  String get contactFolderRuleFailed => '无法更新此联系人的文件夹规则。';

  @override
  String get homeNoModules => '没有可用模块';

  @override
  String get homeRailShowMenu => '显示菜单';

  @override
  String get homeRailHideMenu => '隐藏菜单';

  @override
  String get homeSplitResizeLeftPane => '调整左侧窗格大小';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return '左侧窗格宽度：$percent%';
  }

  @override
  String get homeRailCalendar => '日历';

  @override
  String get homeSyncTooltip => '立即同步';

  @override
  String get homeSearchPlaceholderTabs => '搜索标签页';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return '搜索$tab';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder => '搜索此设备上的消息';

  @override
  String homeSearchFilterLabel(Object filter) {
    return '筛选：$filter';
  }

  @override
  String get blocklistFilterAll => '全部已屏蔽';

  @override
  String get draftsFilterAll => '所有草稿';

  @override
  String get draftsFilterAttachments => '含附件';

  @override
  String get chatsFilterAll => '所有聊天';

  @override
  String get chatsFilterContacts => '联系人';

  @override
  String get chatsFilterNonContacts => '非联系人';

  @override
  String get chatsFilterXmppOnly => '仅 XMPP';

  @override
  String get chatsFilterEmailOnly => '仅邮件';

  @override
  String get chatsFilterHidden => '已隐藏';

  @override
  String get spamFilterAll => '所有垃圾邮件';

  @override
  String get spamFilterEmail => '邮件';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => '仅直接';

  @override
  String get chatFilterAllWithContact => '全部（含联系人）';

  @override
  String get chatSearchMessages => '搜索消息';

  @override
  String get chatSearchOnDeviceEmailPlaceholder => '搜索此设备上的邮件';

  @override
  String get chatSearchSortNewestFirst => '最新优先';

  @override
  String get chatSearchSortOldestFirst => '最早优先';

  @override
  String get chatSearchAnySubject => '任何主题';

  @override
  String get chatSearchExcludeSubject => '排除主题';

  @override
  String get chatSearchImportantOnly => '仅重要';

  @override
  String get chatSearchFailed => '搜索失败';

  @override
  String get chatSearchInProgress => '正在搜索…';

  @override
  String get chatSearchEmptyPrompt => '匹配结果会显示在下方对话中。';

  @override
  String get chatSearchNoMatches => '没有匹配项。调整筛选或换个搜索词。';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '显示 $count 个匹配结果。',
      one: '显示 $count 个匹配结果。',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return '从“$location”导入邮件历史，以包含较早邮件。';
  }

  @override
  String filterTooltip(Object label) {
    return '筛选 • $label';
  }

  @override
  String get chatSearchClose => '关闭搜索';

  @override
  String get chatEmailWebViewTipTitle => '查看完整电子邮件';

  @override
  String get chatEmailWebViewTipDescription => '点按消息气泡以打开完整电子邮件视图。';

  @override
  String get commonSearch => '搜索';

  @override
  String get commonClear => '清除';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConnect => '连接';

  @override
  String get commonSort => '排序';

  @override
  String get commonFilter => '筛选';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label：$value';
  }

  @override
  String get spamEmpty => '还没有垃圾邮件';

  @override
  String get spamMoveToInbox => '不是垃圾邮件';

  @override
  String get spamMoveToastTitle => '已更新';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat 不再将 $chatTitle 标记为垃圾邮件。';
  }

  @override
  String get chatSpamUpdateFailed => '更新垃圾邮件状态失败。';

  @override
  String chatSpamSent(Object chatTitle) {
    return '已将 $chatTitle 标记为垃圾邮件。';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return '已移除 $chatTitle 的发件人过滤规则。';
  }

  @override
  String get chatSpamReportedTitle => '已举报';

  @override
  String get chatSpamRestoredTitle => '已恢复';

  @override
  String get chatMembersLoading => '正在加载成员';

  @override
  String get chatMembersLoadingEllipsis => '正在加载成员…';

  @override
  String get chatAttachmentConfirmTitle => '加载附件？';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return '请只加载你信任的发件人的附件。\n\n是否加载来自 $sender 的附件？';
  }

  @override
  String get chatAttachmentConfirmButton => '加载';

  @override
  String get attachmentGalleryRosterTrustLabel => '自动下载来自此用户的文件';

  @override
  String get attachmentGalleryRosterTrustHint => '你可以稍后在聊天设置中关闭。';

  @override
  String get attachmentGalleryChatTrustLabel => '始终允许此聊天中的附件';

  @override
  String get attachmentGalleryChatTrustHint => '你可以稍后在聊天设置中关闭。';

  @override
  String get attachmentGalleryRosterErrorTitle => '无法添加联系人';

  @override
  String get attachmentGalleryRosterErrorMessage => '已下载此附件一次，但自动下载仍被禁用。';

  @override
  String get attachmentGalleryErrorMessage => '无法加载附件。';

  @override
  String get attachmentGallerySortFilterLabel => '排序';

  @override
  String get attachmentGalleryTypeFilterLabel => '类型';

  @override
  String get attachmentGallerySourceFilterLabel => '来源';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter：$value';
  }

  @override
  String get attachmentGalleryAllLabel => '全部';

  @override
  String get attachmentGalleryImagesLabel => '图片';

  @override
  String get attachmentGalleryVideosLabel => '视频';

  @override
  String get attachmentGalleryFilesLabel => '文件';

  @override
  String get attachmentGallerySentLabel => '已发送';

  @override
  String get attachmentGalleryReceivedLabel => '已接收';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => '网格视图';

  @override
  String get attachmentGalleryLayoutListLabel => '列表视图';

  @override
  String get attachmentGallerySortNameAscLabel => '名称 A-Z';

  @override
  String get attachmentGallerySortNameDescLabel => '名称 Z-A';

  @override
  String get attachmentGallerySortSizeAscLabel => '大小从小到大';

  @override
  String get attachmentGallerySortSizeDescLabel => '大小从大到小';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder => '搜索此设备上的附件';

  @override
  String get chatOpenLinkTitle => '打开外部链接？';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return '打开此地址？\n$url\n\n目标：$host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return '打开前请仔细检查此地址：\n$url\n\n目标：$host';
  }

  @override
  String get chatOpenLinkConfirm => '打开链接';

  @override
  String chatInvalidLink(Object url) {
    return '无效的链接：$url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return '无法打开 $host';
  }

  @override
  String get chatSaveAsDraft => '保存为草稿';

  @override
  String get chatDraftUnavailable => '暂时无法使用草稿。';

  @override
  String get chatDraftMissingContent => '请先添加消息、主题或附件再保存。';

  @override
  String get chatDraftSaved => '已保存到草稿。';

  @override
  String get chatDraftSaveFailed => '无法保存草稿，请重试。';

  @override
  String get chatInvitePermissionDenied => '你没有权限邀请用户加入此聊天室。';

  @override
  String get chatInviteDomainRestricted => '邀请仅限你账号所在的域名。';

  @override
  String get chatInviteAlreadyMember => '该用户已是成员。';

  @override
  String get chatInviteSent => '邀请已发送。';

  @override
  String get chatInviteSendFailed => '发送邀请失败。';

  @override
  String get chatInviteRevoked => '邀请已撤销';

  @override
  String get chatInviteRevokeFailed => '撤销邀请失败。';

  @override
  String get chatInviteJoinSuccess => '已加入聊天室。';

  @override
  String get chatInviteJoinFailed => '无法加入聊天室。';

  @override
  String get chatNicknameUpdated => '昵称已更新。';

  @override
  String get chatNicknameUpdateFailed => '无法更改昵称。';

  @override
  String get chatLeaveRoomFailed => '无法离开群组。';

  @override
  String get chatDestroyRoomFailed => '无法删除群组。';

  @override
  String get chatRoomAvatarPermissionDenied => '你没有权限更新群组头像。';

  @override
  String get chatRoomAvatarUpdated => '群组头像已更新。';

  @override
  String get chatRoomAvatarUpdateFailed => '无法更新群组头像。';

  @override
  String get chatPinPermissionDenied => '你没有权限在此群组中置顶消息。';

  @override
  String get chatMessageSentAgain => '消息已再次发送。';

  @override
  String get chatMessageForwarded => '消息已转发。';

  @override
  String get chatMessageForwardFailed => '无法转发消息。';

  @override
  String get chatMessageAddedToFolder => '消息已添加到文件夹。';

  @override
  String get chatMessageAddToFolderFailed => '无法将消息添加到文件夹。';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return '已为 $nickname 请求执行 $action。';
  }

  @override
  String get chatModerationFailed => '无法完成该操作。请检查权限或网络连接。';

  @override
  String get chatAttachmentInaccessible => '所选文件无法访问。';

  @override
  String get chatAttachmentFailed => '无法添加附件。';

  @override
  String get chatAttachmentView => '查看';

  @override
  String get chatAttachmentRetry => '重试上传';

  @override
  String get chatAttachmentRemove => '移除附件';

  @override
  String get commonClose => '关闭';

  @override
  String get toastWhoopsTitle => '糟糕';

  @override
  String get toastHeadsUpTitle => '提醒';

  @override
  String get toastAllSetTitle => '完成';

  @override
  String get chatRoomMembers => '聊天室成员';

  @override
  String get chatCloseSettings => '关闭设置';

  @override
  String get chatSettings => '聊天设置';

  @override
  String get chatEmptySearch => '没有匹配项';

  @override
  String get chatEmptyMessages => '没有消息';

  @override
  String get chatNoMessagePreview => '暂无消息预览';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      '邮件加载时间比平时更长。请检查网络连接。如果缺少旧邮件，请前往「设置 → 数据」使用「导入邮件历史」。';

  @override
  String get chatComposerEmailHint => '发送邮件消息';

  @override
  String get chatComposerEmailWatermark => '由 Axichat 发送';

  @override
  String get chatComposerDropFiles => '拖放文件';

  @override
  String get chatTransportChoiceTitle => '选择发送方式';

  @override
  String chatTransportChoiceMessage(Object address) {
    return '你想通过哪种方式给 $address 发消息？';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => '发送消息';

  @override
  String chatComposerFromHint(Object address) {
    return '发送自 $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle => '开始新消息？';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      '从所选帐户发送此回复时，无法可靠地保留邮件会话关联。你可以移除引用，将其作为新消息发送。';

  @override
  String get chatCrossAccountReplyStartNew => '开始新消息';

  @override
  String get chatComposerEmptyMessage => '消息不能为空。';

  @override
  String get chatComposerEmailUnavailable => '此聊天无法发送邮件。';

  @override
  String get chatComposerFileUploadUnavailable => '此服务器不支持文件上传。';

  @override
  String get chatComposerSelectRecipient => '请选择至少一个收件人。';

  @override
  String get chatComposerEmailRecipientUnavailable => '一个或多个收件人无法使用邮件。';

  @override
  String get chatComposerEmailAttachmentRecipientRequired => '请添加邮件收件人以发送附件。';

  @override
  String get chatComposerDraftRecipientsUnavailable => '无法解析此草稿的收件人。';

  @override
  String get chatComposerSendFailed => '消息发送失败，请重试。';

  @override
  String composerSendFailedTo(String names) {
    return '未能发送给$names。';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return '无法确认是否已发送给$names。';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return '尚未尝试发送给$names。';
  }

  @override
  String get chatComposerPartialSendWarning => '部分内容可能已经发送。再次发送此草稿可能会产生重复内容。';

  @override
  String get chatComposerAttachmentBundleFailed => '无法打包附件，请重试。';

  @override
  String get chatEmailOfflineRetryMessage => '邮件离线。同步恢复后再试。';

  @override
  String get chatEmailOfflineDraftsFallback => '邮件离线。消息将保存到草稿，直到连接恢复。';

  @override
  String get chatEmailSyncRefreshing => '邮件同步正在刷新...';

  @override
  String get chatEmailSyncFailed => '邮件同步失败，请重试。';

  @override
  String get chatReadOnly => '只读';

  @override
  String get chatUnarchivePrompt => '取消存档后才能发送新消息。';

  @override
  String get chatEmojiPicker => '表情选择器';

  @override
  String get emojiSkinTone => '肤色';

  @override
  String get emojiSkinToneAsShown => '按显示效果';

  @override
  String get emojiSkinToneLight => '浅色';

  @override
  String get emojiSkinToneMediumLight => '中浅色';

  @override
  String get emojiSkinToneMedium => '中等';

  @override
  String get emojiSkinToneMediumDark => '中深色';

  @override
  String get emojiSkinToneDark => '深色';

  @override
  String get emojiNoRecents => '暂无最近使用的表情';

  @override
  String get emojiCategoryRecent => '最近使用';

  @override
  String get emojiCategorySmileys => '表情与人物';

  @override
  String get emojiCategoryAnimals => '动物与自然';

  @override
  String get emojiCategoryFoods => '食物与饮料';

  @override
  String get emojiCategoryActivities => '活动';

  @override
  String get emojiCategoryTravel => '旅行与地点';

  @override
  String get emojiCategoryObjects => '物品';

  @override
  String get emojiCategorySymbols => '符号';

  @override
  String get emojiCategoryFlags => '旗帜';

  @override
  String get emojiBackspace => '退格';

  @override
  String get calendarLocationHistorySuggestion => '来自你的任务';

  @override
  String get calendarLocationSuggestedSuggestion => '建议';

  @override
  String get chatShowingDirectOnly => '仅显示直接消息';

  @override
  String get chatShowingAll => '显示所有消息';

  @override
  String get chatMuteNotifications => '静音通知';

  @override
  String get chatEnableNotifications => '启用通知';

  @override
  String get chatMoveToInbox => '移到收件箱';

  @override
  String get chatReportSpam => '标记为垃圾信息';

  @override
  String get chatInvite => '邀请';

  @override
  String get chatReactionsNone => '还没有表情回应';

  @override
  String get chatReactionsPrompt => '点按表情以添加或移除你的回应';

  @override
  String get chatReactionsPick => '选择一个表情来回应';

  @override
  String get chatMucReferencePending => '正在等待房间确认，随后才能使用回复、置顶和回应。';

  @override
  String get chatMucReferenceUnavailable => '房间确认这条消息后，才能使用回复、置顶和回应。';

  @override
  String get chatActionReply => '回复';

  @override
  String get chatActionForward => '转发';

  @override
  String get chatActionResend => '重新发送';

  @override
  String get chatActionSendAgain => '再次发送...';

  @override
  String get chatActionEdit => '编辑';

  @override
  String get chatActionRevoke => '撤回';

  @override
  String get chatActionCopy => '复制';

  @override
  String get chatActionCopySubject => '复制主题';

  @override
  String get chatActionShare => '分享';

  @override
  String get chatActionAddToCalendar => '添加到日历';

  @override
  String get chatCalendarTaskCopyActionLabel => '复制到日历';

  @override
  String get chatCalendarTaskImportConfirmTitle => '添加到日历？';

  @override
  String get chatCalendarTaskImportConfirmMessage => '此任务来自聊天。添加到你的日历以便管理或编辑。';

  @override
  String get chatCalendarTaskImportConfirmLabel => '添加到日历';

  @override
  String get chatCalendarTaskImportCancelLabel => '暂不';

  @override
  String get chatCalendarTaskCopyUnavailableMessage => '日历不可用。';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage => '任务已添加。';

  @override
  String get chatCalendarTaskCopySuccessMessage => '任务已复制。';

  @override
  String get chatActionDetails => '详情';

  @override
  String get chatActionSelect => '选择';

  @override
  String get chatActionReact => '回应';

  @override
  String get chatContactRenameAction => '重命名';

  @override
  String get chatContactEditAction => '编辑联系人';

  @override
  String get chatContactRenameTooltip => '重命名联系人';

  @override
  String get chatVerifiedServerAnnouncementTooltip => '已验证的服务器公告';

  @override
  String get chatContactRenameTitle => '重命名联系人';

  @override
  String get chatContactRenameDescription => '选择此联系人的显示名称。';

  @override
  String get chatContactRenamePlaceholder => '显示名称';

  @override
  String get chatContactRenameReset => '恢复默认';

  @override
  String get chatContactRenameSave => '保存';

  @override
  String get chatContactRenameSuccess => '显示名称已更新';

  @override
  String get chatContactRenameFailure => '无法重命名联系人';

  @override
  String get chatComposerSemantics => '消息输入框';

  @override
  String get draftSaved => '草稿已保存';

  @override
  String get draftAutosaved => '已保存';

  @override
  String get draftAutosaving => '正在自动保存…';

  @override
  String get draftAutosave => '自动保存';

  @override
  String get draftErrorTitle => '糟糕';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': '蓝色',
      'gray': '灰色',
      'green': '绿色',
      'neutral': '中性色',
      'orange': '橙色',
      'red': '红色',
      'rose': '玫瑰色',
      'slate': '石板色',
      'stone': '石色',
      'violet': '紫罗兰色',
      'yellow': '黄色',
      'zinc': '锌灰色',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => '暂时无法获取套餐名称';

  @override
  String get draftEmptyTitle => '空草稿';

  @override
  String settingsOverridesCount(int count) {
    return '$count 个聊天使用自定义设置';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return '默认发件人姓名：$name';
  }

  @override
  String get chatEncryptionSummary => '使用 OMEMO 加密消息正文和文件。';

  @override
  String get emailRecipientRulesIntro => '按发件人、收件人或抄送地址归类收到的邮件。';

  @override
  String get draftNoRecipients => '没有收件人';

  @override
  String get draftSeparateEmails => '每位收件人都会单独收到一封邮件。';

  @override
  String get draftSeparateEmailsMixed => '通过邮件接收的收件人会各自收到一封邮件。';

  @override
  String get draftSubjectSemantics => '邮件主题';

  @override
  String get draftSubjectHintOptional => '主题（可选）';

  @override
  String get draftMessageSemantics => '消息正文';

  @override
  String get draftMessageHint => '消息';

  @override
  String get draftSendingStatus => '正在发送...';

  @override
  String get draftSendingEllipsis => '正在发送…';

  @override
  String get draftSend => '发送草稿';

  @override
  String get emailSendConfirmTitle => '发送前检查邮件';

  @override
  String get emailSendConfirmMessage => '发送前请确认下方的收件人和正文。';

  @override
  String get emailSendConfirmRecipientsLabel => '收件人';

  @override
  String get emailSendConfirmBodyLabel => '正文';

  @override
  String get emailSendConfirmEmptyBody => '（无正文）';

  @override
  String get emailSendConfirmDontShowAgain => '不再显示';

  @override
  String get draftDiscard => '丢弃';

  @override
  String get draftGoBack => '返回';

  @override
  String get conversationSendingAccount => '发送账户';

  @override
  String get conversationChooseAccount => '选择发送账户';

  @override
  String get conversationOpenWith => '使用账户打开';

  @override
  String get conversationAccountUnavailable => '帐户不可用';

  @override
  String conversationPrincipalOnly(String account) {
    return '此操作仅可通过 $account 使用。不支持关联账户。';
  }

  @override
  String get chatSettingsSafety => '安全';

  @override
  String get draftSave => '保存草稿';

  @override
  String get recipientOpenGroupChat => '请打开群聊发送消息。';

  @override
  String get draftGroupUnsupported => '群聊不支持保存草稿。';

  @override
  String get draftDuplicate => '复制草稿';

  @override
  String get draftDuplicated => '草稿已复制。';

  @override
  String get draftDuplicateFailed => '无法复制草稿。';

  @override
  String get draftUnsavedChangesTitle => '未保存的更改';

  @override
  String get draftAttachmentInaccessible => '所选文件不可访问。';

  @override
  String get draftAttachmentFailed => '无法添加附件。';

  @override
  String get draftDiscarded => '草稿已丢弃。';

  @override
  String get draftDiscardFailed => '无法丢弃草稿，请重试。';

  @override
  String get draftSendFailed => '草稿发送失败。';

  @override
  String get draftSendInProgress => '此草稿仍在发送中。请等待当前发送完成后再重新打开或修改。';

  @override
  String get draftConflictTitle => '选择要保留的草稿';

  @override
  String get draftConflictDescription => '此草稿已在多个设备上更改。请选择一个完整版本；各版本不会合并。';

  @override
  String get draftConflictDiscardedVersion => '已丢弃的草稿';

  @override
  String get draftConflictSentVersion => '已发送的草稿';

  @override
  String get draftConflictKeepVersion => '保留此版本';

  @override
  String get draftConflictChanged => '冲突已发生变化。请查看最新版本。';

  @override
  String get draftConflictUnavailable => '无法获取草稿冲突。请重试。';

  @override
  String get draftConflictSendBlocked => '请重新打开此草稿，检查后再发送。';

  @override
  String get draftSyncPayloadTooLarge => '内容过大，无法同步';

  @override
  String get draftSyncAttachmentUnavailable => '附件不可用';

  @override
  String get messageXmppContentTooLong => '此消息太大，无法通过 XMPP 发送。请缩短消息或引用内容。';

  @override
  String get messageEmailSubjectTooLong => '邮件主题过长。请缩短后再发送。';

  @override
  String get messageReactionLimitReached =>
      '你已达到这条消息的表情回应数量上限。请先移除一个自己的表情回应，再添加新的。';

  @override
  String get draftSyncFailed => '无法同步';

  @override
  String draftLastModified(String timestamp) {
    return '最后修改：$timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry => '请关闭此草稿，然后重试同步。';

  @override
  String get draftSyncRetryFailed => '无法重试草稿同步。';

  @override
  String get draftSearchOlder => '搜索较早的草稿';

  @override
  String get draftLoadOlder => '加载较早的草稿';

  @override
  String get draftHistoryPageChecked => '已检查较早的草稿';

  @override
  String get draftHistoryCheckAgain => '未找到更多草稿';

  @override
  String get draftHistoryLoadFailed => '无法加载较早的草稿';

  @override
  String get draftRefreshIncomplete => '部分草稿更新尚未加载。';

  @override
  String get draftHistoryReconnect => '重新连接以加载较早的草稿。';

  @override
  String get draftHistoryUnavailable => '此账号无法查看草稿历史。';

  @override
  String get emailSubmissionUnknown => 'Axichat 无法确认此邮件是否已发送。再次发送可能会产生重复邮件。';

  @override
  String get emailSubmissionLocalRecordFailed =>
      '邮件已被接受发送，但 Axichat 无法在此设备上保存其状态。';

  @override
  String get draftOpen => '打开草稿';

  @override
  String get draftPartialSendNotice => '部分内容可能已经发送。再次发送此草稿可能会产生重复内容。';

  @override
  String get draftSent => '已发送';

  @override
  String get draftSentClearFailed => '消息已发送，但无法清除已保存的草稿。请先丢弃该草稿再继续编辑。';

  @override
  String get draftValidationNoContent => '请添加主题、消息或附件';

  @override
  String draftFileMissing(Object path) {
    return '文件在 $path 不存在。';
  }

  @override
  String get draftAttachmentPreview => '预览';

  @override
  String get draftRemoveAttachment => '移除附件';

  @override
  String get draftNoAttachments => '尚无附件';

  @override
  String get draftAttachmentsLabel => '附件';

  @override
  String get draftAddAttachment => '添加附件';

  @override
  String draftTaskDue(Object date) {
    return '截止 $date';
  }

  @override
  String get draftTaskNoSchedule => '暂无日程';

  @override
  String get draftTaskUntitled => '未命名任务';

  @override
  String get chatBack => '返回';

  @override
  String get chatErrorLabel => '错误！';

  @override
  String get chatSelfTitle => '我';

  @override
  String get chatSenderYou => '你';

  @override
  String get chatInviteAlreadyInRoom => '已在此房间。';

  @override
  String get chatInviteWrongAccount => '此邀请不适用于该账号。';

  @override
  String get chatShareNoText => '消息没有可分享的文本。';

  @override
  String get chatShareFallbackSubject => 'Axichat 消息';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return '来自 $chatTitle';
  }

  @override
  String get chatCalendarNoText => '消息没有可添加到日历的文本。';

  @override
  String get chatCalendarUnavailable => '日历当前不可用。';

  @override
  String get chatCopyNoText => '选中的消息没有可复制的文本。';

  @override
  String get chatCopySuccessMessage => '已复制到剪贴板';

  @override
  String get chatShareSelectedNoText => '选中的消息没有可分享的文本。';

  @override
  String get chatForwardInviteForbidden => '邀请无法转发。';

  @override
  String get chatForwardedMessageHeader => '转发的消息';

  @override
  String get chatForwardedFromLabel => '发件人';

  @override
  String get chatForwardedDateLabel => '日期';

  @override
  String get chatForwardedSubjectLabel => '主题';

  @override
  String get chatAddToCalendarNoText => '选中的消息没有可添加到日历的文本。';

  @override
  String get chatComposerAttachmentWarning => '大附件会分别发送给每个收件人，可能需要更长时间送达。';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '收件人',
      one: '收件人',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return '主题“$subject”发送给$count$recipientLabel失败。';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return '发送给$count$recipientLabel失败。';
  }

  @override
  String get chatFanOutRetry => '重试';

  @override
  String get chatSubjectSemantics => '邮件主题';

  @override
  String get chatSubjectHint => '主题';

  @override
  String get chatCollapseLongEmails => '折叠长邮件';

  @override
  String get chatExpandLongEmails => '展开长邮件';

  @override
  String get chatAttachmentTooltip => '附件';

  @override
  String get chatImportantMessagesTooltip => '重要消息';

  @override
  String get chatPinnedMessagesTooltip => '置顶消息';

  @override
  String get chatPinnedMessagesTitle => '置顶消息';

  @override
  String get chatAddMessageToFolder => '添加到文件夹...';

  @override
  String get chatPinMessage => '置顶消息';

  @override
  String get chatUnpinMessage => '取消置顶';

  @override
  String get chatPinMessageUnavailable => '这条消息暂时无法置顶。';

  @override
  String get chatMessageAlreadyPinned => '已置顶。';

  @override
  String get chatMessagePinned => '消息已置顶。';

  @override
  String get chatMessageUnpinned => '消息已取消置顶。';

  @override
  String get chatPinnedEmptyState => '暂无置顶消息。';

  @override
  String get chatPinnedLoadFailure => '置顶消息加载失败。';

  @override
  String get chatPinnedMissingMessage => '置顶消息不可用。';

  @override
  String get chatPinnedNoticeBanner => '新的置顶消息';

  @override
  String get importantMessagesEmpty => '还没有重要消息';

  @override
  String get chatSendMessageTooltip => '发送消息';

  @override
  String get chatBlockAction => '屏蔽';

  @override
  String get chatReactionMore => '更多';

  @override
  String get chatQuotedNoContent => '（无内容）';

  @override
  String get chatReplyingTo => '回复：';

  @override
  String get chatReplyingToComposer => '回复给...';

  @override
  String get chatForwardPrefix => '转发：';

  @override
  String get chatCancelReply => '取消回复';

  @override
  String get chatMessageRetracted => '（已撤回）';

  @override
  String get chatMessageEdited => '（已编辑）';

  @override
  String get chatGuestAttachmentsDisabled => '预览中已禁用附件。';

  @override
  String get chatGuestSubtitle => '访客预览 • 本地存储';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count 条更多',
      one: '+1 条更多',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => '收起';

  @override
  String recipientsSemantics(int count, Object state) {
    return '收件人 $count，$state';
  }

  @override
  String get recipientsStateCollapsed => '已收起';

  @override
  String get recipientsStateExpanded => '已展开';

  @override
  String get recipientsHintExpand => '点击展开';

  @override
  String get recipientsHintCollapse => '点击收起';

  @override
  String get recipientsHeaderTitle => '发送至...';

  @override
  String get recipientsFallbackLabel => '收件人';

  @override
  String get recipientsAddHint => '添加...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return '移除 $recipient';
  }

  @override
  String get chatGuestScriptWelcome => '欢迎使用 Axichat：在一个地方处理聊天、邮件和日历。';

  @override
  String get chatGuestScriptExternalQuestion => '看起来很简洁。我能给不用 Axichat 的人发消息吗？';

  @override
  String get chatGuestScriptExternalAnswer =>
      '可以：把聊天格式的邮件发送到 Gmail、Outlook、Tuta 等。如果双方都用 Axichat，还能获得群聊、表情反馈、送达回执等。';

  @override
  String get chatGuestScriptOfflineQuestion => '离线或访客模式可以用吗？';

  @override
  String get chatGuestScriptOfflineAnswer => '可以：离线功能内置，日历在访客模式下也能在无账号、无网络时工作。';

  @override
  String get chatGuestScriptKeepUpQuestion => '它如何帮助我跟进所有事情？';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      '我们的日历支持明确排程、艾森豪威尔矩阵、拖拽和提醒，让你专注重要事项。';

  @override
  String get chatGuestScriptBubbleTip => '点按消息气泡可打开转发、回复和表情回应等选项。';

  @override
  String get calendarAddTaskTitle => '添加任务';

  @override
  String get calendarTaskNameRequired => '任务名称 *';

  @override
  String get calendarTaskNameHint => '任务名称';

  @override
  String get calendarDescriptionHint => '描述（可选）';

  @override
  String get calendarLocationHint => '位置（可选）';

  @override
  String get calendarScheduleLabel => '安排';

  @override
  String get calendarDeadlineLabel => '截止日期';

  @override
  String get calendarInlineReminderDeadlineRequired => '选择截止日期和时间。';

  @override
  String get calendarRepeatLabel => '重复';

  @override
  String get calendarCancel => '取消';

  @override
  String get calendarAddTaskAction => '添加任务';

  @override
  String get calendarSelectionMode => '选择模式';

  @override
  String get calendarExit => '退出';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已选 # 个任务',
      one: '已选 # 个任务',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => '操作';

  @override
  String get calendarSetPriority => '设置优先级';

  @override
  String get calendarClearSelection => '清除选择';

  @override
  String get calendarExportSelected => '导出所选';

  @override
  String get calendarDeleteSelected => '删除所选';

  @override
  String get calendarBatchEdit => '批量编辑';

  @override
  String get calendarBatchTitle => '标题';

  @override
  String get calendarBatchTitleHint => '为所选任务设置标题';

  @override
  String get calendarBatchDescription => '描述';

  @override
  String get calendarBatchDescriptionHint => '设置描述（留空即清除）';

  @override
  String get calendarBatchLocation => '位置';

  @override
  String get calendarBatchLocationHint => '设置位置（留空即清除）';

  @override
  String get calendarApplyChanges => '应用更改';

  @override
  String get calendarAdjustTime => '调整时间';

  @override
  String get calendarSelectionRequired => '在应用更改前请选择任务。';

  @override
  String get calendarSelectionNone => '请先选择要导出的任务。';

  @override
  String get calendarSelectionChangesApplied => '更改已应用到所选任务。';

  @override
  String get calendarSelectionNoPending => '没有待应用的更改。';

  @override
  String get calendarSelectionTitleBlank => '标题不能为空。';

  @override
  String get calendarSelectionUnsavedChangesTitle => '待处理的选择更改';

  @override
  String get calendarSelectionUnsavedChangesMessage => '离开选择模式前应用更改？';

  @override
  String get calendarSelectionDiscardChanges => '放弃';

  @override
  String get calendarExportReady => '导出已保存。';

  @override
  String calendarExportFailed(Object error) {
    return '无法导出所选任务：$error';
  }

  @override
  String get commonBack => '返回';

  @override
  String get commonGoBack => '返回';

  @override
  String get authVerifyPasswordAction => '验证密码';

  @override
  String get emailEncryptionEnableAction => '启用加密';

  @override
  String get emailEncryptionChooseKeyAction => '选择密钥设置';

  @override
  String get composeTitle => '撰写';

  @override
  String get draftComposeMessage => '撰写消息';

  @override
  String get draftCompose => '撰写';

  @override
  String get draftNewMessage => '新消息';

  @override
  String get draftRestore => '还原';

  @override
  String get draftRestoreAction => '从草稿还原';

  @override
  String get draftForwardConvertAction => '以纯文本编辑';

  @override
  String get draftForwardRemoveText => '移除转发的文本';

  @override
  String get draftMinimize => '最小化';

  @override
  String get draftUndo => '撤销';

  @override
  String get draftRedo => '重做';

  @override
  String get draftExpand => '展开';

  @override
  String get draftExitFullscreen => '退出全屏';

  @override
  String get draftCloseComposer => '关闭编辑器';

  @override
  String get draftsEmpty => '尚无草稿';

  @override
  String get draftsEmptyWithAttachments => '没有带附件的草稿';

  @override
  String get draftsDeleteConfirm => '删除草稿？';

  @override
  String get draftNoSubject => '（无主题）';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位收件人',
      one: '$count 位收件人',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => '正在创建您的账户…';

  @override
  String get authSecuringLogin => '正在保护您的登录…';

  @override
  String get authLoggingIn => '正在登录…';

  @override
  String get authCancelLogin => '取消登录';

  @override
  String get authToggleSignup => '新用户？注册';

  @override
  String get authToggleLogin => '已有账户？登录';

  @override
  String get authGuestCalendarCta => '试用日历（访客模式）';

  @override
  String get authLogin => '登录';

  @override
  String get authRememberMeLabel => '在此设备上记住我';

  @override
  String get authSignUp => '注册';

  @override
  String get authToggleSelected => '当前选择';

  @override
  String authToggleSelectHint(Object label) {
    return '点击以选择 $label';
  }

  @override
  String get authUsername => '用户名';

  @override
  String get authUsernameRequired => '请输入用户名';

  @override
  String get authUsernameRules =>
      '使用 4–20 个字符。以小写字母（a–z）开头，之后可使用小写字母、数字（0–9）、句点、下划线或连字符。';

  @override
  String get authUsernameCaseInsensitive => '请使用小写字母。';

  @override
  String get authPassword => '密码';

  @override
  String get authPasswordConfirm => '确认密码';

  @override
  String get authPasswordRequired => '请输入密码';

  @override
  String authPasswordMaxLength(Object max) {
    return '长度必须不超过 $max 个字符';
  }

  @override
  String get authPasswordsMismatch => '两次密码不一致';

  @override
  String get authPasswordPending => '正在检查密码安全性';

  @override
  String get authPasswordStrength => '密码强度';

  @override
  String get authPasswordBreached => '此密码曾出现在数据泄露中。';

  @override
  String get authPasswordSafetyUnavailable => '无法检查密码安全性。';

  @override
  String get authPasswordStrengthNone => '无';

  @override
  String get authPasswordStrengthWeak => '弱';

  @override
  String get authPasswordStrengthMedium => '中';

  @override
  String get authPasswordStrengthStronger => '较强';

  @override
  String get authPasswordRiskAcknowledgement => '我了解风险';

  @override
  String get authPasswordRiskError => '请勾选上方的复选框以继续。';

  @override
  String get authPasswordRiskAllowBreach => '即使此密码出现在泄漏中也允许使用。';

  @override
  String get authPasswordRiskAllowWeak => '即使此密码被视为弱也允许使用。';

  @override
  String get authPasswordRiskAllowUnavailable => '即使无法检查此密码是否出现在泄露中也允许使用。';

  @override
  String get authSignupPending => '正在注册';

  @override
  String get authLoginPending => '正在登录';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      '欢迎来到消息和电子邮件的下一次进化。\n\nAxichat 仍然鲜为人知，所以当前存储空间限制较低，消息也只会在服务器上保留 31 天。限制后续会逐步提高。请在 https://github.com/axichat/axichat/issues 报告 bug。\n\n点按消息气泡可以使用很多功能。试着点一下这一条。\n\n为了更可靠地接收消息，我们建议通过设置页面启用后台通知。';

  @override
  String get signupTitle => '注册';

  @override
  String get signupAccountChoiceTitle => '创建账号';

  @override
  String get signupAccountChoiceDescription =>
      '在 axi.chat 创建 axi.im 账号，然后返回此处登录。';

  @override
  String get signupCreateOnWebsite => '在 axi.chat 创建账号';

  @override
  String get signupUseAnotherServer => '使用其他服务器';

  @override
  String get signupStepUsername => '选择用户名';

  @override
  String get signupStepPassword => '创建密码';

  @override
  String get signupStepCaptcha => '验证验证码';

  @override
  String get signupStepSetup => '设置';

  @override
  String signupErrorPrefix(Object message) {
    return '错误：$message';
  }

  @override
  String get signupChooseServer => '选择服务器';

  @override
  String get signupCustomEndpointRequired => '请选择服务器以继续。';

  @override
  String get signupRegisterPrefix => '在 ';

  @override
  String get signupRegisterFormSuffix => ' 创建 axi.im 账户，然后在此登录。你也可以选择自定义服务器。';

  @override
  String get signupCustomServerDomainRequired => '请输入自定义服务器域名。';

  @override
  String get authCustomServerTrailingDot => '请移除服务器域名末尾的句点。';

  @override
  String get signupCaptchaUnavailable => '验证码不可用';

  @override
  String get signupCaptchaChallenge => '验证码挑战';

  @override
  String get signupCaptchaFailed => '验证码加载失败。请刷新重试。';

  @override
  String get signupCaptchaLoading => '正在加载验证码';

  @override
  String get signupCaptchaInstructions => '请输入验证码图片中的字符。';

  @override
  String get signupCaptchaReload => '重新加载验证码';

  @override
  String get signupCaptchaReloadHint => '看不清时获取新的验证码图片。';

  @override
  String get signupCaptchaPlaceholder => '输入上方文字';

  @override
  String get signupCaptchaValidation => '输入图片中的文字';

  @override
  String get signupContinue => '继续';

  @override
  String get signupProgressLabel => '注册进度';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return '第 $current/$total 步：$currentLabel。已完成 $percent%。';
  }

  @override
  String get signupProgressSection => '账户设置';

  @override
  String get signupPasswordStrength => '密码强度';

  @override
  String get signupPasswordBreached => '该密码出现在泄露的数据库中。';

  @override
  String get signupStrengthNone => '无';

  @override
  String get signupStrengthWeak => '弱';

  @override
  String get signupStrengthMedium => '中';

  @override
  String get signupStrengthStronger => '较强';

  @override
  String get signupRiskAcknowledgement => '我了解风险';

  @override
  String get signupRiskError => '请勾选上方的复选框以继续。';

  @override
  String get signupRiskAllowBreach => '即使此密码出现在泄漏中也允许使用。';

  @override
  String get signupRiskAllowWeak => '即使此密码被视为弱也允许使用。';

  @override
  String get signupCaptchaErrorMessage => '无法加载验证码。\n请点击刷新重试。';

  @override
  String get signupAvatarRenderError => '无法渲染该头像。';

  @override
  String get signupAvatarLoadError => '无法加载该头像。';

  @override
  String get signupAvatarReadError => '无法读取该图像。';

  @override
  String get signupAvatarOpenError => '无法打开该文件。';

  @override
  String get signupAvatarInvalidImage => '该文件不是有效的图像。';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return '头像大小必须小于 $kilobytes KB。';
  }

  @override
  String get signupAvatarProcessError => '无法处理该图像。';

  @override
  String get signupAvatarEdit => '编辑头像';

  @override
  String get signupAvatarUploadImage => '上传图片';

  @override
  String get signupAvatarUpload => '上传';

  @override
  String get signupAvatarShuffle => '随机默认头像';

  @override
  String get signupAvatarMenuDescription => '创建 XMPP 账号后才会发布头像。';

  @override
  String get avatarSaveAvatar => '保存头像';

  @override
  String get avatarUseThis => '设置头像';

  @override
  String get signupAvatarBackgroundColor => '背景颜色';

  @override
  String get signupAvatarDefaultsTitle => '默认头像';

  @override
  String get signupAvatarCategoryAbstract => '抽象';

  @override
  String get signupAvatarCategoryScience => '科学';

  @override
  String get signupAvatarCategorySports => '体育';

  @override
  String get signupAvatarCategoryMusic => '音乐';

  @override
  String get notificationsRestartTitle => '重启应用以启用通知';

  @override
  String get notificationsRestartSubtitle =>
      '权限已开启。请关闭并重新打开 Axichat，以开始在后台接收消息。';

  @override
  String get notificationsMessageToggle => '后台通知';

  @override
  String get notificationsPermissionEnabled => '此设备已允许通知。';

  @override
  String get notificationsPermissionDisabled => '此设备未允许通知。';

  @override
  String get notificationsPermissionEnable => '启用通知';

  @override
  String get notificationsPermissionSettings => '打开通知设置';

  @override
  String get notificationsPermissionFailed => '无法更新通知权限。请重试。';

  @override
  String get notificationsRequiresRestart => 'Axichat 在后台运行时继续接收消息。';

  @override
  String get notificationsDialogTitle => '启用消息通知';

  @override
  String get notificationsDialogIgnore => '暂不';

  @override
  String get notificationsDialogContinue => '启用通知';

  @override
  String get notificationsDialogDescription =>
      '让 Axichat 在后台运行时继续接收消息。你可以稍后将个别聊天静音。';

  @override
  String get calendarAdjustStartMinus => '开始 -15 分';

  @override
  String get calendarAdjustStartPlus => '开始 +15 分';

  @override
  String get calendarAdjustEndMinus => '结束 -15 分';

  @override
  String get calendarAdjustEndPlus => '结束 +15 分';

  @override
  String get calendarCopyToClipboardAction => '复制到剪贴板';

  @override
  String calendarCopyLocation(Object location) {
    return '地点：$location';
  }

  @override
  String get calendarTaskCopied => '任务已复制';

  @override
  String get calendarTaskCopiedPasteInstructionPointer => '任务已复制。右键点击日历单元格以粘贴。';

  @override
  String get calendarTaskCopiedPasteInstructionTouch => '任务已复制。长按日历单元格以粘贴。';

  @override
  String get calendarTaskCopiedClipboard => '任务已复制到剪贴板';

  @override
  String get calendarCopyTask => '复制任务';

  @override
  String get calendarDeleteTask => '删除任务';

  @override
  String get calendarSelectionNoneShort => '未选择任务。';

  @override
  String get calendarSelectionMixedRecurrence => '任务的重复设置不同。更改将应用于所有选中的任务。';

  @override
  String get calendarSelectionNoTasksHint => '未选择任务。请在日历中使用“选择”来挑选要编辑的任务。';

  @override
  String get calendarSelectionRemove => '从选择中移除';

  @override
  String get calendarAdvancedLabel => '高级';

  @override
  String get calendarTaskDetailsSection => '详情';

  @override
  String get calendarTaskSortTooltip => '排序任务';

  @override
  String get calendarTaskSortManual => '手动';

  @override
  String get calendarTaskOrderSaveFailed => '无法保存任务顺序。';

  @override
  String get calendarReminderOrderSaveFailed => '无法保存提醒顺序。';

  @override
  String get calendarTaskSortDateAdded => '添加日期';

  @override
  String get calendarTaskSortImportance => '重要性';

  @override
  String get calendarUnscheduledTitle => '未安排的任务';

  @override
  String get calendarUnscheduledEmptyLabel => '暂无未安排的任务';

  @override
  String get calendarUnscheduledEmptyHint => '你添加的任务会显示在这里';

  @override
  String get calendarRemindersTitle => '提醒';

  @override
  String get calendarRemindersEmptyLabel => '暂时没有提醒';

  @override
  String get calendarRemindersEmptyHint => '添加截止时间即可创建提醒';

  @override
  String get calendarNothingHere => '这里还没有内容';

  @override
  String get calendarTaskNotFound => '未找到任务';

  @override
  String get calendarDayEventsTitle => '当天事件';

  @override
  String get calendarDayEventsEmpty => '此日期没有当天事件';

  @override
  String get calendarMonthEmpty => '本月没有事件或会议';

  @override
  String get calendarMonthAgendaTitle => '会议和全天事件';

  @override
  String get calendarMonthAgendaDescription => '请在日视图中查看已安排的任务。';

  @override
  String get calendarDayEventsAdd => '添加日程事件';

  @override
  String get accessibilityNewContactLabel => '联系地址';

  @override
  String get accessibilityNewContactHint => 'zhangsan@example.com';

  @override
  String get accessibilityStartChat => '开始聊天';

  @override
  String get accessibilityStartChatHint => '提交此地址以开始对话。';

  @override
  String get accessibilityMessagesEmpty => '暂无消息';

  @override
  String get accessibilityMessageNoContent => '无消息内容';

  @override
  String get accessibilityActionsTitle => '操作';

  @override
  String get accessibilityReadNewMessages => '阅读新消息';

  @override
  String get accessibilityUnreadSummaryDescription => '专注于包含未读消息的会话';

  @override
  String get accessibilityStartNewChat => '开始新的聊天';

  @override
  String get accessibilityStartNewChatDescription => '选择联系人或输入地址';

  @override
  String get accessibilityInvitesTitle => '邀请';

  @override
  String get accessibilityPendingInvites => '等待中的邀请';

  @override
  String get accessibilityAcceptInvite => '接受邀请';

  @override
  String get accessibilityInviteAccepted => '已接受邀请';

  @override
  String get accessibilityInviteDismissed => '已拒绝邀请';

  @override
  String get accessibilityInviteUpdateFailed => '无法更新邀请';

  @override
  String get accessibilityUnreadEmpty => '没有未读会话';

  @override
  String get accessibilityInvitesEmpty => '没有待处理的邀请';

  @override
  String get accessibilityMessagesTitle => '消息';

  @override
  String get accessibilityNoConversationSelected => '未选择会话';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return '$name 的消息';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender 于 $timestamp：$body';
  }

  @override
  String get accessibilityMessageSent => '消息已发送。';

  @override
  String get accessibilityDiscardWarning => '再次离开即可丢弃未保存的更改。';

  @override
  String get accessibilityDraftLoaded => '草稿已加载。按 Escape 退出或保存以保留更改。';

  @override
  String accessibilityDraftLabel(Object id) {
    return '草稿 $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return '发给 $recipients 的草稿';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return '来自 $sender 的新消息，时间 $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return '附件：$filename';
  }

  @override
  String get accessibilityAttachmentGeneric => '附件';

  @override
  String get accessibilityUploadAvailable => '上传可用';

  @override
  String get accessibilityUnknownContact => '未知联系人';

  @override
  String get accessibilityChooseContact => '选择联系人';

  @override
  String get accessibilityUnreadConversations => '未读会话';

  @override
  String get accessibilityStartNewAddress => '输入新地址';

  @override
  String accessibilityConversationWith(Object name) {
    return '与 $name 的对话';
  }

  @override
  String get accessibilityConversationLabel => '对话';

  @override
  String get accessibilityDialogLabel => '辅助功能操作对话框';

  @override
  String get accessibilityDialogHint =>
      '按 Tab 查看快捷键说明，在列表中使用方向键，按住 Shift 加方向键在组之间移动，或按 Escape 退出。';

  @override
  String get accessibilityNoActionsAvailable => '当前没有可用操作';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return '第 $position/$total 步：$label。激活以跳转到此步骤。';
  }

  @override
  String get accessibilityShortcutOpenMenu => '打开菜单';

  @override
  String get accessibilityShortcutBack => '后退一步或关闭';

  @override
  String get accessibilityShortcutNextFocus => '下一个焦点目标';

  @override
  String get accessibilityShortcutPreviousFocus => '上一个焦点目标';

  @override
  String get accessibilityShortcutActivateItem => '激活项目';

  @override
  String get accessibilityShortcutNextItem => '下一个项目';

  @override
  String get accessibilityShortcutPreviousItem => '上一个项目';

  @override
  String get accessibilityShortcutNextGroup => '下一个分组';

  @override
  String get accessibilityShortcutPreviousGroup => '上一个分组';

  @override
  String get accessibilityShortcutFirstItem => '第一个项目';

  @override
  String get accessibilityShortcutLastItem => '最后一个项目';

  @override
  String get shortcutEnableTitle => '启用键盘快捷键？';

  @override
  String get shortcutEnableDescription => '在此设备上启用快捷键并立即执行命令。你可以在设置中更改快捷键。';

  @override
  String get shortcutEnable => '启用';

  @override
  String get shortcutKeepOff => '保持关闭';

  @override
  String get shortcutRestore => '恢复默认设置';

  @override
  String get shortcutUnassigned => '未分配';

  @override
  String get shortcutRecord => '按下组合键。按 Esc 取消。';

  @override
  String get shortcutReserved => '请选择 Ctrl 或 ⌘ 加字母或数字的其他组合。';

  @override
  String get shortcutDuplicate => '此快捷键已被占用。';

  @override
  String get shortcutNavigation => '键盘导航';

  @override
  String get shortcutZoomReset => '重置缩放';

  @override
  String get accessibilityKeyboardShortcutsTitle => '键盘快捷键';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return '键盘快捷键：$description';
  }

  @override
  String get accessibilityTextFieldHint => '输入文本。按 Tab 前进，或按 Escape 返回或关闭菜单。';

  @override
  String get accessibilityLoadingLabel => '加载中';

  @override
  String get accessibilityComposerPlaceholder => '输入消息';

  @override
  String accessibilityRecipientLabel(Object name) {
    return '收件人 $name';
  }

  @override
  String get accessibilityRecipientRemoveHint => '按退格或删除键移除';

  @override
  String get accessibilityMessageActionsLabel => '消息操作';

  @override
  String get accessibilityMessageActionsHint => '保存为草稿或发送此消息';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return '第 $position 条消息，共 $total 条';
  }

  @override
  String get accessibilityNoMessages => '没有消息';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return '来自 $sender 于 $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return '来自 $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      '使用方向键在消息间移动。按住 Shift 加方向键切换分组。按 Escape 退出。';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return '$section 分区，包含 $count 项';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return '操作列表，共 $count 项';
  }

  @override
  String get accessibilityActionListHint =>
      '使用方向键移动，按住 Shift 加方向键切换分组，Home/End 跳转，Enter 激活，Escape 退出。';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return '$section 中的第 $position 个项目，共 $total 个';
  }

  @override
  String get accessibilityActionReadOnlyHint => '使用方向键浏览列表';

  @override
  String get accessibilityActionActivateHint => '按 Enter 激活';

  @override
  String get accessibilityDismissHighlight => '关闭提示';

  @override
  String get accessibilityNeedsAttention => '需要关注';

  @override
  String get profileJumpToTop => '返回顶部';

  @override
  String get settingsWebsiteLabel => '网站';

  @override
  String get settingsDonateLabel => '捐赠';

  @override
  String get settingsSupportAxichat => '支持 Axichat';

  @override
  String get settingsDonationDescription => '捐赠有助于维护 Axichat 和维持服务器运行。';

  @override
  String get settingsDonationDonated => '我已捐赠';

  @override
  String get settingsDonationThanks => '感谢您支持 Axichat！';

  @override
  String get settingsDonationHidden => '您仍可在 Axichat 网站或设置 → 关于 → 捐赠中捐赠。';

  @override
  String get profileFeedbackPromptTitle => '请帮助我们改进 Axichat';

  @override
  String get profileFeedbackReadAll => '我们会阅读所有反馈。';

  @override
  String get profileFeedbackIssueQuestion => 'Axichat 中有没有令人困扰或无法正常使用的地方？';

  @override
  String get profileFeedbackFeatureQuestion => '有没有你希望添加的功能？';

  @override
  String get profileFeedbackAction => '反馈';

  @override
  String get profileFeedbackAlreadyResponded => '已回复';

  @override
  String get profileFeedbackHide => '隐藏';

  @override
  String get profileFeedbackDontAskAgain => '不再询问';

  @override
  String get profileFeedbackAnswerPlaceholder => '输入反馈';

  @override
  String get profileFeedbackAnswerRequired => '请至少回答一个问题后再发送。';

  @override
  String get profileFeedbackEmailSubject => 'Axichat 反馈';

  @override
  String get profileFeedbackThankYou => '感谢你帮助我们改进 Axichat！';

  @override
  String get profileFeedbackSendFailed => '无法发送反馈。';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      '这是你的 Jabber ID，由用户名和域名组成，是你在 XMPP 网络中的唯一地址。';

  @override
  String get profileResourceDescription =>
      '这是你的 XMPP 资源。每台设备都有自己的资源，因此手机和电脑的在线状态可以不同。';

  @override
  String get profileStatusPlaceholder => '状态消息';

  @override
  String get profileArchives => '查看存档';

  @override
  String get profileEditAvatar => '编辑头像';

  @override
  String get profileLinkedEmailAccounts => '邮箱账户';

  @override
  String get externalEmailAccountsTitle => '已连接的电子邮件帐户';

  @override
  String get externalEmailAccountsDescription => '在 Axichat 中阅读和管理你现有的邮件。';

  @override
  String get externalEmailAccountsDeviceNotice => '请在每台使用的设备上分别连接每个账户。';

  @override
  String get externalEmailAccountsEmpty => '此设备尚未连接任何外部电子邮件帐户。';

  @override
  String get externalEmailAccountAdd => '连接电子邮件帐户';

  @override
  String get externalEmailAccountUpdatePassword => '编辑账号设置';

  @override
  String get externalEmailAccountAddressLabel => '电子邮件地址';

  @override
  String get externalEmailAccountAppPasswordLabel => '应用专用密码';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      '请在邮件服务商的安全设置中创建应用专用密码。常用的帐户密码可能无法使用。';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      '如果使用 Gmail，请开启两步验证，并在 Google 帐户的安全设置中为 Axichat 创建一个 16 位应用专用密码。';

  @override
  String get externalEmailAccountStatusConnected => '已连接';

  @override
  String get externalEmailAccountStatusAuthenticationRequired => '需要登录';

  @override
  String get externalEmailAccountRemoveTitle => '从此设备移除电子邮件帐户？';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat 将不再在此设备上连接 $account。已导入 Axichat 的邮件会保留在本地历史记录中。服务商处的邮箱和其他设备上的连接不会改变。';
  }

  @override
  String get externalEmailAccountInvalidAddress => '请输入有效的电子邮件地址。';

  @override
  String get externalEmailAccountMissingPassword => '请输入服务商要求的密码。';

  @override
  String get externalEmailAccountDuplicate => '该电子邮件帐户已在此设备上连接。';

  @override
  String get externalEmailAccountPrincipalAddress => '请连接主 Axichat 账户以外的账户。';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      '服务商拒绝了登录。请检查登录名、密码及服务商的设置说明。';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat 无法配置此电子邮件帐户。请检查邮件服务商的设置，然后重试。';

  @override
  String get externalEmailAccountUnavailable => '目前无法连接外部电子邮件帐户。';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return '接收邮箱：$mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return '接收邮箱：$mailbox · 回复帐户：$sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return '通过 $mailbox 接收';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      '目前无法从此邮箱发送。您可以在另一个聊天中使用主账户。';

  @override
  String get chatExternalMailboxUpgrade => '升级';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return '仅限已发送的消息 · 在此设备上连接 $mailbox，即可接收邮件并查看历史记录。';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return '当前方案下，在 $mailbox 收到的邮件为只读。';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return '从 $principal 回复';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return '请重新连接 $sender 以发送此草稿，或切换到 $principal。';
  }

  @override
  String get profileBlocklistTitle => '屏蔽列表';

  @override
  String get profileChangePassword => '更改密码';

  @override
  String get profileDeleteAccount => '删除账户';

  @override
  String profileExportActionLabel(Object label) {
    return '导出$label';
  }

  @override
  String get profileExportXmppMessagesLabel => 'XMPP 消息';

  @override
  String get profileExportXmppContactsLabel => 'XMPP 联系人';

  @override
  String get profileExportEmailMessagesLabel => '电子邮件 (.eml)';

  @override
  String get profileExportEmailContactsLabel => '电子邮件联系人';

  @override
  String profileExportShareText(Object label) {
    return 'Axichat 导出：$label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Axichat $label 导出';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return '$label 导出已保存。';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return '没有可导出的$label。';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return '无法导出$label。';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return '$label 导出文件太大，无法保存在此设备上。';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return '$label导出已保存，但有警告。部分电子邮件内容或附件未包含在内；请查看 ZIP 中的 warnings.txt。';
  }

  @override
  String get profileMessageExportWarningTitle => '导出消息';

  @override
  String get profileMessageExportWarningMessage => '消息导出未加密，可能会被其他应用或云服务读取。';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return '此平台不支持分享。$label 导出已保存到 $path。';
  }

  @override
  String get profileExportCopyPathAction => '复制路径';

  @override
  String get profileExportPathCopiedMessage => '导出路径已复制到剪贴板。';

  @override
  String get profileExportFormatTitle => '选择导出格式';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle => '适用于大多数通讯录。';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle => '标准联系人名片。';

  @override
  String get profileExportCsvHeaderName => '姓名';

  @override
  String get profileExportCsvHeaderAddress => '地址';

  @override
  String get profileExportContactsFilenameFallback => '联系人';

  @override
  String get termsAcceptLabel => '我接受条款和条件';

  @override
  String get termsAgreementPrefix => '您同意我们的';

  @override
  String get termsAgreementTerms => '条款';

  @override
  String get termsAgreementAnd => ' 和 ';

  @override
  String get termsAgreementPrivacy => '隐私';

  @override
  String get termsAgreementError => '你必须接受条款和条件';

  @override
  String get commonContinue => '继续';

  @override
  String get commonDelete => '删除';

  @override
  String get commonSave => '保存';

  @override
  String get commonRetry => '重试';

  @override
  String get commonRemove => '移除';

  @override
  String get commonSend => '发送';

  @override
  String get commonDismiss => '关闭';

  @override
  String get settingsButtonLabel => '设置';

  @override
  String get settingsSectionAccount => '账号';

  @override
  String get settingsSectionData => '数据';

  @override
  String get settingsSectionImportant => '重要';

  @override
  String get settingsSectionAppearance => '外观';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionSecurity => '安全';

  @override
  String get settingsSyncStatusNotSynced => '未同步';

  @override
  String get settingsSaveStatusNotSaved => '未保存';

  @override
  String get settingsSyncStatusDeviceOnly => '仅此设备';

  @override
  String get settingsSyncStatusSyncing => '正在同步';

  @override
  String settingsOverridesList(Object chats) {
    return '使用不同设置的聊天：$chats';
  }

  @override
  String get settingsOverridesResetAll => '重置聊天自定义设置';

  @override
  String get settingsSyncFailureMessage => '设置已保存到本机，但同步失败。';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsThemeMode => '主题模式';

  @override
  String get settingsThemeModeSystem => '系统';

  @override
  String get settingsThemeModeLight => '浅色';

  @override
  String get settingsThemeModeDark => '深色';

  @override
  String get settingsColorScheme => '配色方案';

  @override
  String get settingsAppIcon => '应用图标';

  @override
  String get settingsAppIconWhiteOnBlack => '黑底白色';

  @override
  String get settingsAppIconBlackOnWhite => '白底黑色';

  @override
  String get settingsAppIconChangeFailure => '无法更改应用图标。';

  @override
  String get settingsMessageAlignment => '消息对齐方式';

  @override
  String get settingsMessageAlignmentAlternating => '左右对齐';

  @override
  String get settingsMessageAlignmentLeft => '全部靠左';

  @override
  String get settingsMessageTextSize => '消息文字大小';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => '彩色头像';

  @override
  String get settingsColorfulAvatarsDescription => '为每个头像生成不同的背景颜色。';

  @override
  String get settingsLowMotion => '减少动态效果';

  @override
  String get settingsLowMotionDescription => '暂停装饰性动画，同时遵循系统设置。';

  @override
  String get settingsSyncNotices => '左下角进度浮层';

  @override
  String get settingsSyncNoticesDescription => '后台同步状态。加密和操作反馈仍会显示。';

  @override
  String get settingsSyncNoticesAll => '显示全部';

  @override
  String get settingsSyncNoticesErrors => '仅显示错误';

  @override
  String get settingsSyncNoticesHidden => '全部隐藏';

  @override
  String get settingsSectionChats => '聊天偏好';

  @override
  String get settingsSectionEmail => '邮件偏好';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsAboutAxichat => '关于 Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\n本程序是自由软件：你可以根据自由软件基金会发布的 GNU Affero 通用公共许可证条款重新分发和/或修改它，可以选择许可证第 3 版，或（由你选择）任何后续版本。\n\n本程序的发布是希望它有用，但不提供任何担保；甚至不提供适销性或特定用途适用性的默示担保。详情请参见 GNU Affero 通用公共许可证。\n\n你应该已经随本程序收到 GNU Affero 通用公共许可证的副本。如果没有，请参见 <https://www.gnu.org/licenses/>。';

  @override
  String get settingsTermsLabel => '条款';

  @override
  String get settingsPrivacyLabel => '隐私';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications => '静音所有通知';

  @override
  String get settingsMuteAllNotificationsDescription => '在此设备上关闭聊天和邮件通知。';

  @override
  String get settingsMuteChatNotifications => '静音聊天通知';

  @override
  String get settingsMuteChatNotificationsDescription => '在此设备上停止接收聊天消息通知。';

  @override
  String get settingsMuteEmailNotifications => '静音邮件通知';

  @override
  String get settingsMuteEmailNotificationsDescription => '在此设备上停止接收邮件消息通知。';

  @override
  String get settingsMuteNotifications => '静音通知';

  @override
  String get settingsMuteNotificationsDescription => '停止接收消息通知。';

  @override
  String get settingsNotificationPreviews => '通知预览';

  @override
  String get settingsNotificationPreviewsDescription => '在通知和锁屏上显示消息内容。';

  @override
  String get settingsChatReadReceipts => '发送聊天已读回执';

  @override
  String get settingsChatReadReceiptsDescription =>
      '开启后，在应用处于活动状态时打开聊天会为可见消息发送已读回执。';

  @override
  String get settingsChatSendOnEnter => '按 Enter 发送聊天消息';

  @override
  String get settingsChatSendOnEnterDescription =>
      '开启后，按 Enter 发送聊天消息；按 Shift+Enter 插入新行。';

  @override
  String get settingsEmailReadReceipts => '发送邮件已读回执';

  @override
  String get settingsEmailReadReceiptsDescription =>
      '开启后，在应用处于活动状态时打开邮件聊天会为可见消息发送已读回执（MDN）。';

  @override
  String get settingsEmailSenderDisplayName => '邮件发件人姓名';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      '收件人可在“发件人”字段中看到的姓名。这不会更改你的电子邮件地址。';

  @override
  String get externalEmailSenderNameDefaultHint => '留空后，发件人仅显示电子邮件地址。';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return '已保存的发件人姓名：$displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => '仅显示电子邮件地址';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return '首选：$displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => '编辑';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle => '邮件发件人姓名';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      '选择用于外发邮件的发件人姓名。';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => '全名';

  @override
  String get settingsEmailSenderDisplayNameReset => '使用地址默认值';

  @override
  String get settingsEmailSenderDisplayNameInvalid => '请输入发件人姓名。';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return '发件人姓名不能超过 $max $unit。';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure => '无法更新发件人姓名。请重试。';

  @override
  String get settingsEmailSenderDisplayNameReadFailure => '无法加载已保存的发件人姓名。';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      '无法确认是否保存成功。请刷新以查看已保存的姓名。';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => '未应用';

  @override
  String get settingsEmailSendOnEnter => '按 Enter 发送邮件消息';

  @override
  String get settingsEmailSendOnEnterDescription =>
      '开启后，按 Enter 发送邮件消息；按 Shift+Enter 插入新行。';

  @override
  String get settingsEmailSendConfirmation => '发送邮件前确认';

  @override
  String get settingsEmailSendConfirmationDescription =>
      '每次发送邮件前显示包含收件人和正文的检查提示。';

  @override
  String get settingsEmailComposerWatermark => '添加「Sent from Axichat」';

  @override
  String get settingsEmailComposerWatermarkDescription => '在新邮件中预填可编辑或移除的文字。';

  @override
  String get settingsTypingIndicators => '发送正在输入指示';

  @override
  String get settingsTypingIndicatorsDescription => '让聊天中的其他人看到你正在输入。';

  @override
  String get authCustomServerTitle => '自定义服务器';

  @override
  String get authCustomServerDescription =>
      '选择账户域名。留空则使用 axi.im。若使用自定义服务器，请输入其域名；配置步骤见 https://github.com/axichat/selfhost。';

  @override
  String get authCustomServerSignupDescription =>
      '输入要注册的自定义服务器域名。自定义服务器必须先按照 https://github.com/axichat/selfhost 配置，此应用才能在其上创建账户。';

  @override
  String get authCustomServerLinkAccounts =>
      '如需使用已有的聊天或电子邮件账户，请先登录 Axichat，再打开「设置 → 账户」，选择「连接现有聊天账户」或「连接现有电子邮件账户」。';

  @override
  String get authCustomServerDomainOrIp => '域名';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => '使用 DNS';

  @override
  String get authCustomServerUseSrv => '使用 SRV';

  @override
  String get authCustomServerRequireDnssec => '需要 DNSSEC';

  @override
  String get authCustomServerXmppHostPlaceholder => 'XMPP 主机（可选）';

  @override
  String get authCustomServerPortPlaceholder => '端口';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'SMTP 主机（可选）';

  @override
  String get authCustomServerImapHostPlaceholder => 'IMAP 主机（可选）';

  @override
  String get authCustomServerApiPortPlaceholder => 'API 端口';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      '邮箱开通服务 URL（可选）';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder => '邮箱公共令牌（可选）';

  @override
  String get authCustomServerReset => '重置为 axi.im';

  @override
  String get authCustomServerOpenSettings => '打开自定义服务器设置';

  @override
  String get authCustomServerAdvancedHint => '高级服务器选项会保持隐藏，直到你点击用户名后缀。';

  @override
  String get authUnregisterTitle => '注销';

  @override
  String get authUnregisterConfirmTitle => '删除账号？';

  @override
  String get authUnregisterConfirmMessage => '这将永久删除你的账号和本地数据。此操作无法撤销。';

  @override
  String get authUnregisterConfirmAction => '删除账号';

  @override
  String get authUnregisterProgressLabel => '正在等待删除账户';

  @override
  String get authPasswordPlaceholder => '密码';

  @override
  String get authPasswordCurrentPlaceholder => '旧密码';

  @override
  String get authPasswordNewPlaceholder => '新密码';

  @override
  String get authPasswordConfirmNewPlaceholder => '确认新密码';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      '此账号使用设备托管密码。在此设备上修改密码时不需要输入当前密码。';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      '此账号使用设备托管密码。删除账号时，Axichat 会自动使用该密码进行确认。';

  @override
  String get authChangePasswordProgressLabel => '正在等待修改密码';

  @override
  String get authLogoutTitle => '退出登录';

  @override
  String get authLogoutNormal => '退出登录';

  @override
  String get authLogoutNormalDescription => '退出此账户。';

  @override
  String get authLogoutInProgressDescription => '正在完成退出登录。请稍候。';

  @override
  String get authLogoutBurn => '销毁账户';

  @override
  String get authLogoutBurnDescription => '退出并清除此账户的本地数据。';

  @override
  String get chatAttachmentBlockedTitle => '附件已被阻止';

  @override
  String get chatEmailImageBlockedLabel => '图片已被阻止';

  @override
  String get chatEmailImageFailedLabel => '图片加载失败';

  @override
  String get chatEmailLoadImagesButton => '加载图片';

  @override
  String get chatEmailInteractiveContentBlockedLabel => '为安全起见，互动内容已被屏蔽';

  @override
  String get chatEmailUnblockInteractiveContentButton => '解除屏蔽';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return '于 $timestamp，$sender 写道：';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender 写道：';
  }

  @override
  String get chatEmailExpandQuoted => '展开引用';

  @override
  String get chatEmailCollapseQuoted => '收起引用';

  @override
  String get chatEmailViewOriginalButton => '查看原始邮件';

  @override
  String get chatEmailViewingOriginalButton => '正在查看原始邮件';

  @override
  String get chatEmailOriginalContentConfirmTitle => '查看原始邮件？';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      '查看原始邮件会使用发件人的原始 HTML。Axichat 仍会阻止脚本，远程图片仍遵循你的图片设置，但链接和远程内容可能暴露跟踪或不安全目标。';

  @override
  String get chatEmailInlineImagesUnsupportedLabel => '部分内嵌邮件图片无法显示。';

  @override
  String get chatAttachmentBlockedDescription => '仅在信任未知联系人时加载附件。你确认后我们才会获取。';

  @override
  String get chatAttachmentLoad => '加载附件';

  @override
  String get chatAttachmentUnavailable => '附件不可用';

  @override
  String get chatAttachmentSendFailed => '无法发送附件。';

  @override
  String get chatAttachmentRetryUpload => '重试上传';

  @override
  String get chatAttachmentRemoveAttachment => '移除附件';

  @override
  String get chatAttachmentStatusUploading => '正在上传附件…';

  @override
  String get chatAttachmentStatusQueued => '等待发送';

  @override
  String get chatAttachmentStatusFailed => '上传失败';

  @override
  String get chatAttachmentLoading => '正在加载附件';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return '正在加载 $percent';
  }

  @override
  String get chatAttachmentDownload => '下载附件';

  @override
  String get commonDownload => '下载';

  @override
  String get chatAttachmentPreview => '预览';

  @override
  String get attachmentPreviewUnavailable => '无法预览此文件。';

  @override
  String get chatAttachmentDownloadAndPreview => '下载并预览';

  @override
  String get chatAttachmentDownloadAndOpen => '下载并打开';

  @override
  String get chatAttachmentDownloadAndSave => '下载并保存';

  @override
  String get chatAttachmentDownloadAndShare => '下载并分享';

  @override
  String get chatAttachmentExportTitle => '保存附件？';

  @override
  String get chatAttachmentExportMessage =>
      '这会将附件复制到共享存储。导出内容未加密，可能会被其他应用读取。继续？';

  @override
  String get chatAttachmentExportConfirm => '保存';

  @override
  String get chatAttachmentExportCancel => '取消';

  @override
  String get chatMediaMetadataWarningTitle => '媒体可能包含元数据';

  @override
  String get chatMediaMetadataWarningMessage => '照片和视频可能包含位置和设备信息。继续？';

  @override
  String get chatNotificationPreviewOptionInherit => '使用应用设置';

  @override
  String get chatNotificationPreviewOptionShow => '始终显示预览';

  @override
  String get chatNotificationPreviewOptionHide => '始终隐藏预览';

  @override
  String get chatNotificationBehaviorOptionInherit => '继承全局';

  @override
  String get chatNotificationBehaviorOptionMute => '静音此聊天';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify => '始终通知此聊天';

  @override
  String chatSettingInheritOption(Object value) {
    return '继承（$value）';
  }

  @override
  String get chatSettingStateOn => '开';

  @override
  String get chatSettingStateOff => '关';

  @override
  String get chatAttachmentUnavailableDevice => '此设备上已无法获取该附件';

  @override
  String get chatAttachmentInvalidLink => '无效的附件链接';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return '无法打开 $target';
  }

  @override
  String get chatAttachmentTypeMismatchTitle => '附件类型不匹配';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return '此附件声明类型为 $declared，但文件看起来像 $detected。打开它可能不安全。要继续吗？';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => '仍要打开';

  @override
  String get chatAttachmentHighRiskTitle => '可能不安全的文件';

  @override
  String get chatAttachmentHighRiskMessage =>
      '此文件类型在打开时可能有风险。建议先保存并扫描后再打开。要继续吗？';

  @override
  String get chatAttachmentUnknownSize => '大小未知';

  @override
  String get chatAttachmentOnThisDevice => '在此设备上';

  @override
  String get chatAttachmentNotDownloadedYet => '尚未下载';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message（$fileName）';
  }

  @override
  String get chatAttachmentMenuHint => '打开菜单以查看更多操作。';

  @override
  String get accessibilityActionsLabel => '辅助功能操作';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return '辅助功能操作（$shortcut）';
  }

  @override
  String get shorebirdUpdateAvailable => '有可用更新：请注销并重新启动应用。';

  @override
  String get updatePromptTitle => '有可用更新';

  @override
  String get updatePromptStoreMessage => 'Axichat 有新版本可用。立即更新以安装最新版本。';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'Axichat $version 版本可用。立即更新以安装最新版本。';
  }

  @override
  String get updatePromptPatchReadyTitle => '补丁已就绪';

  @override
  String get updatePromptPatchReadyMessage => '最新 Axichat 补丁已就绪。重启应用以应用补丁。';

  @override
  String get updateStatusStoreAvailable => '有可用更新';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return '有可用更新：v$version';
  }

  @override
  String get updateStatusPatchReady => '补丁已就绪：重启应用以应用';

  @override
  String get updateStatusInProgress => '正在更新。';

  @override
  String get updateActionShowStatus => '查看更新状态';

  @override
  String get updateActionUpdate => '更新';

  @override
  String get updateActionLater => '稍后';

  @override
  String get updateActionOk => '确定';

  @override
  String get updateActionFailed => '无法启动更新。';

  @override
  String get updateActionOpenFailed => '无法打开更新页面。';

  @override
  String get updateActionDeclined => '更新已被拒绝。';

  @override
  String get calendarEditTaskTitle => '编辑任务';

  @override
  String get calendarEditUnsavedChangesTitle => '未保存的更改';

  @override
  String get calendarEditUnsavedChangesMessage => '关闭此任务前保存更改？';

  @override
  String get calendarEditDiscardChanges => '放弃';

  @override
  String get calendarDateTimeLabel => '日期和时间';

  @override
  String get calendarSelectDate => '选择日期';

  @override
  String get calendarSelectTime => '选择时间';

  @override
  String get calendarDurationLabel => '时长';

  @override
  String get calendarSelectDuration => '选择时长';

  @override
  String get calendarCriticalPathRepeatConflict =>
      '关键路径中的任务不能重复。请关闭重复，或从所有活动的关键路径中移除此任务。';

  @override
  String get calendarAddToCriticalPath => '添加到关键路径';

  @override
  String get calendarNoCriticalPathMembership => '不在任何关键路径中';

  @override
  String get calendarGuestTitle => '访客日历';

  @override
  String get calendarGuestBanner => '访客模式 - 不同步';

  @override
  String get calendarGuestModeLabel => '访客模式';

  @override
  String get calendarGuestModeDescription => '登录以同步任务并启用提醒。';

  @override
  String get calendarNoTasksForDate => '此日期没有任务';

  @override
  String get calendarTapToCreateTask => '点击 + 创建新任务';

  @override
  String get calendarQuickStats => '快速统计';

  @override
  String get calendarDueReminders => '到期提醒';

  @override
  String get calendarNextTaskLabel => '下一项任务';

  @override
  String get calendarNone => '无';

  @override
  String get calendarViewLabel => '视图';

  @override
  String get calendarViewDay => '日';

  @override
  String get calendarBackToDayView => '返回日视图';

  @override
  String get calendarViewWeek => '周';

  @override
  String get calendarViewMonth => '月';

  @override
  String get calendarPreviousDate => '上一日期';

  @override
  String get calendarNextDate => '下一日期';

  @override
  String calendarPreviousUnit(Object unit) {
    return '上一$unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return '下一$unit';
  }

  @override
  String get calendarToday => '今天';

  @override
  String get calendarUndo => '撤销';

  @override
  String get calendarRedo => '重做';

  @override
  String get calendarOpeningCreator => '正在打开任务创建器...';

  @override
  String calendarWeekOf(Object date) {
    return '本周 $date';
  }

  @override
  String get calendarStatusCompleted => '已完成';

  @override
  String get calendarStatusOverdue => '已过期';

  @override
  String get calendarStatusDueSoon => '即将到期';

  @override
  String get calendarStatusPending => '待处理';

  @override
  String get calendarTaskCompletedMessage => '任务已完成！';

  @override
  String get calendarTaskUpdatedMessage => '任务已更新！';

  @override
  String get calendarErrorTitle => '错误';

  @override
  String get calendarErrorTaskNotFound => '未找到任务';

  @override
  String get calendarErrorTitleEmpty => '标题不能为空';

  @override
  String get calendarErrorTitleTooLong => '标题过长';

  @override
  String get calendarErrorDescriptionTooLong => '描述过长';

  @override
  String get calendarErrorInputInvalid => '输入无效';

  @override
  String get calendarErrorAddFailed => '添加任务失败';

  @override
  String get calendarErrorUpdateFailed => '更新任务失败';

  @override
  String get calendarErrorDeleteFailed => '删除任务失败';

  @override
  String get calendarErrorNetwork => '网络错误';

  @override
  String get calendarErrorStorage => '存储错误';

  @override
  String get calendarErrorUnknown => '未知错误';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonOpen => '打开';

  @override
  String get commonSelect => '选择';

  @override
  String get commonExport => '导出';

  @override
  String get commonFavorite => '收藏';

  @override
  String get commonUnfavorite => '取消收藏';

  @override
  String get commonArchive => '存档';

  @override
  String get commonUnarchive => '取消存档';

  @override
  String get commonShow => '显示';

  @override
  String get chatMessageViewHtmlAction => '显示 HTML';

  @override
  String get chatMessageShowTextAction => '显示文本';

  @override
  String get commonHide => '隐藏';

  @override
  String get blocklistBlockUser => '屏蔽用户';

  @override
  String get blocklistWaitingForUnblock => '等待解除屏蔽';

  @override
  String get blocklistUnblockAll => '全部解除屏蔽';

  @override
  String get blocklistUnblock => '解除屏蔽';

  @override
  String get blocklistBlock => '屏蔽';

  @override
  String get blocklistAddTooltip => '添加到屏蔽列表';

  @override
  String get blocklistInvalidJid => '请输入有效的地址。';

  @override
  String get blocklistBlockedStatus => '已屏蔽';

  @override
  String blocklistBlockFailed(Object address) {
    return '无法屏蔽 $address。请稍后重试。';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return '无法屏蔽 $count 个地址。请稍后重试。';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return '无法解除屏蔽 $address。请稍后重试。';
  }

  @override
  String blocklistBlocked(Object address) {
    return '已屏蔽 $address。';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return '已屏蔽 $count 个地址。';
  }

  @override
  String blocklistUnblocked(Object address) {
    return '已解除屏蔽 $address。';
  }

  @override
  String get blocklistChangeUnconfirmed => '无法确认更改。请在此帐号重新连接后查看屏蔽列表。';

  @override
  String get blocklistBlockingUnsupported => '服务器不支持屏蔽。';

  @override
  String get blocklistUnblockingUnsupported => '服务器不支持解除屏蔽。';

  @override
  String get blocklistUnblockAllFailed => '无法解除屏蔽用户。请稍后重试。';

  @override
  String get blocklistUnblockAllSuccess => '已解除全部屏蔽。';

  @override
  String get mucChangeNickname => '更改昵称';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return '更改昵称（当前：$current）';
  }

  @override
  String get mucLeaveRoom => '离开房间';

  @override
  String get mucLeaveRoomConfirmTitle => '离开群组？';

  @override
  String get mucLeaveRoomConfirmBody => '你将离开此群组，并且它会在本地关闭，直到你再次加入。';

  @override
  String get mucDestroyRoom => '删除群组';

  @override
  String get mucDestroyRoomConfirmTitle => '删除群组？';

  @override
  String get mucDestroyRoomConfirmBody => '这会为所有成员移除此聊天室，包括当前离线的成员。';

  @override
  String get mucNoMembers => '暂无成员';

  @override
  String get mucInviteUsers => '邀请用户';

  @override
  String get mucSendInvites => '发送邀请';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      '只有你账号所在域名上的一对一 XMPP 联系人才能被邀请加入聊天室。';

  @override
  String get mucChangeNicknameTitle => '更改昵称';

  @override
  String get mucEnterNicknamePlaceholder => '输入昵称';

  @override
  String get mucUpdateNickname => '更新';

  @override
  String get mucMembersTitle => '成员';

  @override
  String get mucMemberListMayBeIncomplete => '此列表可能不完整。服务器或你在房间中的角色可能会隐藏部分成员。';

  @override
  String get mucEditAvatar => '编辑房间头像';

  @override
  String get mucAvatarMenuDescription => '房间成员将看到此头像。';

  @override
  String get mucInviteUser => '邀请用户';

  @override
  String get mucSectionOwners => '所有者';

  @override
  String get mucSectionAdmins => '管理员';

  @override
  String get mucSectionModerators => '版主';

  @override
  String get mucSectionMembers => '成员';

  @override
  String get mucSectionParticipants => '参与者';

  @override
  String get mucSectionVisitors => '访客';

  @override
  String get mucRoleOwner => '所有者';

  @override
  String get mucRoleAdmin => '管理员';

  @override
  String get mucRoleMember => '成员';

  @override
  String get mucRoleParticipant => '参与者';

  @override
  String get mucRoleVisitor => '访客';

  @override
  String get mucRoleModerator => '版主';

  @override
  String get mucActionOpenChat => '打开聊天';

  @override
  String get mucActionKick => '移出';

  @override
  String get mucActionBan => '封禁';

  @override
  String get mucActionMakeMember => '设为成员';

  @override
  String get mucActionMakeAdmin => '设为管理员';

  @override
  String get mucActionMakeOwner => '设为所有者';

  @override
  String get mucActionGrantModerator => '授予版主';

  @override
  String get mucActionRevokeModerator => '撤销版主';

  @override
  String get chatsEmptyList => '暂时没有聊天';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return '从此设备删除 $chatTitle 及其消息？其中的邮件也会从邮箱中删除。其他设备上的副本可能仍会保留。';
  }

  @override
  String get chatsDeleteMessagesOption => '同时删除消息';

  @override
  String get chatsDeleteSuccess => '聊天已删除。';

  @override
  String get chatsExportNoContent => '没有可导出的文本内容';

  @override
  String get chatsExportShareText => '来自 Axichat 的聊天导出';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return '与 $chatTitle 的聊天';
  }

  @override
  String get chatsExportSuccess => '聊天已导出';

  @override
  String get chatsExportIncomplete => '导出已保存，但有警告';

  @override
  String get chatsExportIncompleteMessage =>
      '部分电子邮件内容或附件未包含在内；请查看 ZIP 中的 warnings.txt。';

  @override
  String get chatsExportFailure => '无法导出聊天';

  @override
  String get chatExportWarningTitle => '导出聊天记录';

  @override
  String get chatExportWarningMessage => '聊天导出未加密，可能会被其他应用或云服务读取。';

  @override
  String get chatsArchivedRestored => '聊天已恢复';

  @override
  String get chatsArchivedHint => '聊天已存档（设置 → 已存档聊天）';

  @override
  String get chatsVisibleNotice => '聊天已重新可见';

  @override
  String get chatsHiddenNotice => '聊天已隐藏（使用筛选显示）';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 条未读消息',
      zero: '没有未读消息',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint => '点击取消选择聊天';

  @override
  String get chatsSemanticsSelectHint => '点击选择聊天';

  @override
  String get chatsSemanticsOpenHint => '点击打开聊天';

  @override
  String get chatsHideActions => '隐藏聊天操作';

  @override
  String get chatsShowActions => '显示聊天操作';

  @override
  String get chatsSelectedLabel => '聊天已选择';

  @override
  String get chatsSelectLabel => '选择聊天';

  @override
  String get chatsExportFileLabel => '聊天';

  @override
  String get chatSelectionExportEmptyTitle => '没有可导出的消息';

  @override
  String get chatSelectionExportEmptyMessage => '选择包含文本内容的聊天';

  @override
  String get chatSelectionExportShareText => '来自 Axichat 的聊天导出';

  @override
  String get chatSelectionExportShareSubject => 'Axichat 聊天导出';

  @override
  String get chatSelectionExportReadyTitle => '导出已保存';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已保存 # 个聊天',
      one: '已保存 # 个聊天',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => '导出失败';

  @override
  String get chatSelectionExportFailedMessage => '无法导出所选聊天';

  @override
  String get chatSelectionDeleteConfirmTitle => '删除聊天？';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '从此设备删除 # 个聊天及其消息？这也会删除邮箱中的邮件。其他设备上的副本可能仍会保留。',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => '创建群聊';

  @override
  String get chatsCreateGroupSuccess => '群聊已创建。';

  @override
  String get chatsCreateGroupFailure => '无法创建群聊。';

  @override
  String get chatsCreateGroupAlreadyExists => '已存在同名群聊。';

  @override
  String get chatsRefreshFailed => '同步失败。';

  @override
  String get chatsRoomLabel => '房间';

  @override
  String get chatsCreateChatRoomTitle => '创建聊天室';

  @override
  String get chatsCreateChatRoomAction => '创建房间';

  @override
  String get chatsRoomNamePlaceholder => '名称';

  @override
  String chatsRoomAccountHint(String account) {
    return '此群组将使用 $account。关联账户无法创建群组。';
  }

  @override
  String get chatsRoomNameRequiredError => '房间名称不能为空。';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return '房间名称不能包含$character。';
  }

  @override
  String get chatUnavailable => '此聊天已不可用。';

  @override
  String get chatsArchiveTitle => '存档';

  @override
  String get chatsArchiveEmpty => '暂无已存档聊天';

  @override
  String calendarTileNow(Object title) {
    return '现在：$title';
  }

  @override
  String calendarTileNext(Object title) {
    return '接下来：$title';
  }

  @override
  String get calendarTileNone => '没有即将进行的任务';

  @override
  String get calendarViewDayShort => '日';

  @override
  String get calendarViewWeekShort => '周';

  @override
  String get calendarViewMonthShort => '月';

  @override
  String get calendarShowCompleted => '显示已完成';

  @override
  String get calendarHideCompleted => '隐藏已完成';

  @override
  String get rosterAddTooltip => '添加到联系人';

  @override
  String get rosterAddLabel => '联系人';

  @override
  String get rosterAddTitle => '添加联系人';

  @override
  String rosterAddedToContacts(Object user) {
    return '已将$user添加到联系人。';
  }

  @override
  String get rosterEmpty => '暂无联系人';

  @override
  String get rosterCompose => '撰写';

  @override
  String rosterRemoveConfirm(Object jid) {
    return '将 $jid 从联系人中移除？';
  }

  @override
  String get rosterInvitesEmpty => '暂无邀请';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return '拒绝来自 $jid 的邀请？';
  }

  @override
  String get rosterAddContactTooltip => '添加联系人';

  @override
  String get contactsDisplayNameLabel => '显示名称';

  @override
  String get contactsNewLabel => '新建';

  @override
  String get contactsLocalOnlyLabel => '仅在此设备上';

  @override
  String get contactsNoLongerAvailable => '此联系人已不可用。';

  @override
  String get contactsLoadFailed => '无法加载联系人。';

  @override
  String get contactsDetailsLoadFailed => '无法加载联系人详情。';

  @override
  String get contactsDetailsSectionTitle => '详细信息';

  @override
  String get contactsFolderRoutingDetailLabel => '属于';

  @override
  String get contactsAddressLabel => '地址';

  @override
  String get contactsShowAll => '显示所有联系人';

  @override
  String get contactsStoredLabel => '已保存';

  @override
  String get contactsChatContactLabel => '聊天联系人';

  @override
  String get contactsEmailContactLabel => '邮件联系人';

  @override
  String get contactsMessagesLabel => '消息';

  @override
  String get contactsEmailLabel => '电子邮件';

  @override
  String get contactsMessagesNameLabel => '消息名称';

  @override
  String get contactsEmailNameLabel => '邮件名称';

  @override
  String get contactsGivenNameLabel => '名字';

  @override
  String get contactsAdditionalNameLabel => '中间名';

  @override
  String get contactsFamilyNameLabel => '姓氏';

  @override
  String get contactsPrefixLabel => '前缀';

  @override
  String get contactsSuffixLabel => '后缀';

  @override
  String get contactsNicknameLabel => '昵称';

  @override
  String get contactsOrganizationLabel => '组织';

  @override
  String get contactsBirthdayLabel => '生日';

  @override
  String get contactsAnniversaryLabel => '纪念日';

  @override
  String get contactsEmailsLabel => '邮箱地址';

  @override
  String get contactsXmppAddressesLabel => '聊天地址';

  @override
  String get contactsPhonesLabel => '电话号码';

  @override
  String get contactsUrlsLabel => '网站';

  @override
  String get contactsPostalAddressesLabel => '地址';

  @override
  String get contactsNoteLabel => '备注';

  @override
  String get contactsOnePerLineHint => '每行一个';

  @override
  String get contactsDateValueHint => 'YYYY-MM-DD';

  @override
  String get contactsOpenChat => '打开聊天';

  @override
  String get contactsComposeEmail => '写邮件';

  @override
  String get contactsEmailUnavailableLabel => '电子邮件当前不可用。';

  @override
  String get contactsRemoveContactLabel => '移除联系人';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return '从联系人中移除 $jid？';
  }

  @override
  String get contactsRemoveXmppLabel => '移除聊天联系人';

  @override
  String get contactsRemoveEmailLabel => '移除邮箱联系人';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return '将 $jid 从邮箱联系人中移除？';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => '请输入有效的地址。';

  @override
  String get sessionCapabilityChat => '聊天';

  @override
  String get sessionCapabilityEmail => '邮件';

  @override
  String get sessionCapabilityStatusConnected => '已连接';

  @override
  String get sessionCapabilityStatusConnecting => '正在连接';

  @override
  String get sessionCapabilityStatusError => '错误';

  @override
  String get sessionCapabilityStatusOffline => '离线';

  @override
  String get sessionCapabilityStatusOff => '关闭';

  @override
  String get sessionCapabilityStatusSyncing => '同步中';

  @override
  String get emailSyncMessageSyncing => '正在同步邮件...';

  @override
  String get emailSyncMessageConnecting => '正在连接邮件服务器...';

  @override
  String get emailSyncMessageDisconnected => '已与邮件服务器断开连接。';

  @override
  String get emailSyncMessageGroupMembershipChanged => '邮件群组成员已更改。请重新打开聊天。';

  @override
  String get emailSyncMessageHistorySyncing => '正在同步邮件历史...';

  @override
  String get emailSyncMessageRetrying => '邮件同步将很快重试...';

  @override
  String get emailSyncMessageRefreshing => '正在在中断后刷新邮件同步…';

  @override
  String get emailSyncMessageRefreshFailed => '无法刷新邮件同步。请尝试重新打开应用。';

  @override
  String get authChangePasswordPending => '正在更新密码...';

  @override
  String get authEndpointAdvancedHint => '高级选项';

  @override
  String get authEndpointApiPortPlaceholder => 'API 端口';

  @override
  String get authEndpointDescription => '为此账户配置 XMPP/SMTP 端点。';

  @override
  String get authEndpointDomainPlaceholder => '域名';

  @override
  String get authEndpointPortPlaceholder => '端口';

  @override
  String get authEndpointRequireDnssecLabel => '需要 DNSSEC';

  @override
  String get authEndpointReset => '重置';

  @override
  String get authEndpointSmtpHostPlaceholder => 'SMTP 主机';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => '端点配置';

  @override
  String get authEndpointUseDnsLabel => '使用 DNS';

  @override
  String get authEndpointUseSrvLabel => '使用 SRV';

  @override
  String get authEndpointXmppHostPlaceholder => 'XMPP 主机';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => '正在注销...';

  @override
  String calendarAddTaskError(Object details) {
    return '无法添加任务：$details';
  }

  @override
  String get calendarBackToCalendar => '返回日历';

  @override
  String get calendarLoadingMessage => '正在加载日历...';

  @override
  String get calendarCriticalPathAddTask => '添加任务';

  @override
  String get calendarCriticalPathAddToTitle => '添加到关键路径';

  @override
  String get calendarCriticalPathCreatePrompt => '创建关键路径以开始';

  @override
  String get calendarCriticalPathDragHint => '拖动任务以重新排序';

  @override
  String get calendarTaskDragShowcaseTitle => '拖动任务';

  @override
  String get calendarTaskDragShowcaseDescription =>
      '将任务拖到网格可安排时间，拖到列表可移动或重新排序，拖到屏幕边缘可切换页面，拖到底部栏可切换视图。';

  @override
  String get calendarTaskDragHoldShowcaseTitle => '按住以拖动';

  @override
  String get calendarTaskDragHoldShowcaseDescription => '按住任务即可开始拖动。';

  @override
  String get calendarTaskDragGridDropTipTitle => '安排任务';

  @override
  String get calendarTaskDragGridDropTipDescription => '放到网格中即可安排任务时间。';

  @override
  String get calendarTaskDragListDropTipTitle => '移动任务';

  @override
  String get calendarTaskDragListDropTipDescription => '放到列表中即可移动或重新排序任务。';

  @override
  String get calendarTaskDragPageEdgeTipTitle => '切换页面';

  @override
  String get calendarTaskDragPageEdgeTipDescription => '拖到网格边缘即可切换页面。';

  @override
  String get calendarTaskDragBottomBarTipTitle => '切换视图';

  @override
  String get calendarTaskDragBottomBarTipDescription => '拖到底部栏即可在日程和任务列表之间切换。';

  @override
  String get calendarCriticalPathEmptyTasks => '此路径中暂时没有任务';

  @override
  String get calendarCriticalPathNameEmptyError => '请输入名称';

  @override
  String get calendarCriticalPathNamePlaceholder => '关键路径名称';

  @override
  String get calendarCriticalPathNamePrompt => '名称';

  @override
  String get calendarCriticalPathTaskOrderTitle => '排序任务';

  @override
  String get calendarCriticalPathsAll => '所有路径';

  @override
  String get calendarCriticalPathsEmpty => '还没有关键路径';

  @override
  String get calendarCriticalPathsNew => '新建关键路径';

  @override
  String get calendarCriticalPathRenameTitle => '重命名关键路径';

  @override
  String get calendarCriticalPathDeleteTitle => '删除关键路径';

  @override
  String get calendarCriticalPathsTitle => '关键路径';

  @override
  String get calendarCriticalPathShareAction => '分享到聊天';

  @override
  String get calendarCriticalPathShareTitle => '分享关键路径';

  @override
  String get calendarCriticalPathShareSubtitle => '将关键路径发送到聊天。';

  @override
  String get calendarCriticalPathShareTargetLabel => '分享给';

  @override
  String get calendarCriticalPathShareButtonLabel => '分享';

  @override
  String get calendarCriticalPathShareMissingChats => '没有可用的聊天。';

  @override
  String get calendarCriticalPathShareMissingRecipient => '请选择要分享的聊天。';

  @override
  String get calendarCriticalPathShareMissingService => '日历分享不可用。';

  @override
  String get calendarCriticalPathShareFailed => '分享关键路径失败。';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks => '关键路径至少需要两个可用任务才能分享。';

  @override
  String get calendarCriticalPathShareSuccess => '关键路径已分享。';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '已按顺序完成$completed/$total项任务',
      one: '已按顺序完成$completed/$total项任务',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint => '按列表顺序完成任务以推进进度。';

  @override
  String get calendarCriticalPathProgressLabel => '进度';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => '聚焦';

  @override
  String get calendarCriticalPathUnfocus => '取消聚焦';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '“$name”已聚焦。';
  }

  @override
  String get calendarCriticalPathCompletedLabel => '已完成';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return '保存时将添加到“$name”';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return '已创建“$name”并加入队列';
  }

  @override
  String get calendarCriticalPathUnavailable => '此视图中无法使用关键路径。';

  @override
  String get calendarCriticalPathAddAfterSaveFailed => '任务已保存，但无法添加到关键路径。';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将$count个任务添加到“$name”。',
      one: '已添加到“$name”。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已创建“$name”并添加$count个任务。',
      one: '已创建“$name”并添加任务。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '无法将这些任务添加到关键路径。',
      one: '无法将任务添加到关键路径。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '任务已在此关键路径中。',
      one: '任务已在此关键路径中。',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed => '无法创建关键路径。';

  @override
  String get calendarTaskSearchTitle => '搜索任务';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return '添加到$name';
  }

  @override
  String get calendarTaskSearchSubtitle => '搜索标题、描述、地点、类别、优先级和截止日期。';

  @override
  String get calendarTaskSearchAddToSubtitle => '点按任务以将其追加到关键路径顺序。';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt => '开始输入以搜索任务';

  @override
  String get calendarTaskSearchEmptyNoResults => '没有匹配的任务';

  @override
  String get calendarTaskSearchEmptyHint =>
      '使用过滤条件，如 title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => '已安排';

  @override
  String get calendarTaskSearchFilterUnscheduled => '未安排';

  @override
  String get calendarTaskSearchFilterReminders => '提醒';

  @override
  String get calendarTaskSearchFilterOpen => '未完成';

  @override
  String get calendarTaskSearchFilterCompleted => '已完成';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return '截止 $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return '逾期 · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return '删除“$title”？';
  }

  @override
  String get calendarErrorTitleEmptyFriendly => '标题不能为空';

  @override
  String get calendarExportFormatIcsSubtitle => '用于日历客户端';

  @override
  String get calendarExportFormatIcsTitle => '导出 .ics';

  @override
  String calendarRemovePathConfirm(Object name) {
    return '将此任务从“$name”中移除？';
  }

  @override
  String get calendarSandboxHint => '先在此规划任务，再分配到路径。';

  @override
  String get chatAlertHide => '隐藏';

  @override
  String get chatAlertIgnore => '忽略';

  @override
  String get chatAttachmentTapToLoad => '点击加载';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return '已添加 $recipient';
  }

  @override
  String get chatMessageAddRecipients => '添加收件人';

  @override
  String get chatMessageCreateChat => '创建聊天';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return '无法创建聊天：$reason';
  }

  @override
  String get chatMessageInfoDevice => '设备';

  @override
  String get chatMessageInfoError => '错误';

  @override
  String get chatMessageInfoProtocol => '协议';

  @override
  String get chatMessageInfoTimestamp => '时间戳';

  @override
  String get chatMessageOpenChat => '打开聊天';

  @override
  String get chatMessageStatusDisplayed => '已读';

  @override
  String get chatMessageStatusReceived => '已接收';

  @override
  String get chatMessageStatusSent => '已发送';

  @override
  String get commonActions => '操作';

  @override
  String get commonNext => '下一步';

  @override
  String get commonPrevious => '上一步';

  @override
  String emailDemoAccountLabel(Object account) {
    return '账号：$account';
  }

  @override
  String get emailDemoDefaultMessage => '来自 Axichat 的问候';

  @override
  String get emailDemoDisplayNameSelf => '自己';

  @override
  String get emailDemoErrorMissingPassphrase => '缺少数据库口令。';

  @override
  String get emailDemoErrorMissingPrefix => '缺少数据库前缀。';

  @override
  String get emailDemoErrorMissingProfile => '未找到主配置文件。请先登录。';

  @override
  String get emailDemoMessageLabel => '演示消息';

  @override
  String get emailDemoProvisionButton => '配置邮箱';

  @override
  String get emailDemoSendButton => '发送演示消息';

  @override
  String get emailDemoStatusIdle => '空闲';

  @override
  String emailDemoStatusLabel(Object status) {
    return '状态：$status';
  }

  @override
  String get emailDemoStatusLoginToProvision => '请先登录以配置邮箱。';

  @override
  String get emailDemoStatusNotProvisioned => '未配置';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return '配置失败：$error';
  }

  @override
  String get emailDemoStatusProvisionFirst => '请先配置一个账号。';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return '已配置 $address';
  }

  @override
  String get emailDemoStatusProvisioning => '正在配置邮箱账号…';

  @override
  String get emailDemoStatusReady => '就绪';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return '发送失败：$error';
  }

  @override
  String get emailDemoStatusSending => '正在发送演示消息…';

  @override
  String emailDemoStatusSent(Object id) {
    return '演示消息已发送（id=$id）';
  }

  @override
  String get emailDemoTitle => '邮件传输演示';

  @override
  String get verificationAddLabelPlaceholder => '添加标签';

  @override
  String get verificationFingerprintChanged => '此设备的密钥已更改。请先检查新指纹，再进行验证。';

  @override
  String get verificationFailed => '无法更新加密设置。请重试。';

  @override
  String get verificationCurrentDevice => '当前设备';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'ID：$id';
  }

  @override
  String get verificationNotTrusted => '不受信任';

  @override
  String get verificationRegenerateDevice => '重新生成设备';

  @override
  String get verificationRegenerateWarning => '仅在你是高级用户时才执行此操作。';

  @override
  String get verificationTrustBlind => '盲目信任';

  @override
  String get verificationTrustNone => '不信任';

  @override
  String get verificationTrustVerified => '已验证';

  @override
  String get verificationTrusted => '受信任';

  @override
  String get avatarSavedMessage => '头像已保存。';

  @override
  String get avatarOpenError => '无法打开该文件。';

  @override
  String get avatarReadError => '无法读取该文件。';

  @override
  String get avatarInvalidImageError => '该文件不是有效的图像。';

  @override
  String get avatarProcessError => '无法处理该图像。';

  @override
  String get avatarTemplateLoadError => '无法加载该头像选项。';

  @override
  String get avatarMissingDraftError => '请先选择或创建头像。';

  @override
  String get avatarXmppDisconnectedError => '保存头像前请先连接到 XMPP。';

  @override
  String get avatarPublishRejectedError => '服务器拒绝了头像发布。';

  @override
  String get avatarPublishTimeoutError => '头像上传超时。请重试。';

  @override
  String get avatarPublishGenericError => '无法发布头像。请检查连接并重试。';

  @override
  String get avatarPublishUnexpectedError => '上传头像时发生意外错误。';

  @override
  String get avatarCropTitle => '裁剪与聚焦';

  @override
  String get avatarCropDescription =>
      '拖动或调整方框大小以设置裁剪区域。重置到中心并参照圆形，使其与保存后的头像一致。';

  @override
  String get avatarCropPlaceholder => '添加照片或选择默认头像以调整构图。';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return '$pixels 像素裁剪';
  }

  @override
  String get avatarCropSavedSize => '已保存为 256×256 • < 64 KB';

  @override
  String get avatarBackgroundTitle => '背景颜色';

  @override
  String get avatarBackgroundDescription => '保存前可使用色轮或预设为透明头像着色。';

  @override
  String get avatarBackgroundWheelTitle => '色轮与十六进制';

  @override
  String get avatarBackgroundWheelDescription => '拖动色轮或输入十六进制值。';

  @override
  String get avatarBackgroundTransparent => '透明';

  @override
  String get avatarBackgroundPreview => '预览保存后的圆形着色效果。';

  @override
  String get avatarDefaultsTitle => '默认头像';

  @override
  String get avatarCategoryAbstract => '抽象';

  @override
  String get avatarCategoryStem => 'STEM';

  @override
  String get avatarCategorySports => '体育';

  @override
  String get avatarCategoryMusic => '音乐';

  @override
  String get avatarCategoryMisc => '爱好与游戏';

  @override
  String avatarTemplateAbstract(Object index) {
    return '抽象 $index';
  }

  @override
  String get avatarTemplateAtom => '原子';

  @override
  String get avatarTemplateBeaker => '烧杯';

  @override
  String get avatarTemplateCompass => '指南针';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => '齿轮';

  @override
  String get avatarTemplateGlobe => '地球';

  @override
  String get avatarTemplateLaptop => '笔记本电脑';

  @override
  String get avatarTemplateMicroscope => '显微镜';

  @override
  String get avatarTemplateRobot => '机器人';

  @override
  String get avatarTemplateStethoscope => '听诊器';

  @override
  String get avatarTemplateTelescope => '望远镜';

  @override
  String get avatarTemplateArchery => '射箭';

  @override
  String get avatarTemplateBaseball => '棒球';

  @override
  String get avatarTemplateBasketball => '篮球';

  @override
  String get avatarTemplateBoxing => '拳击';

  @override
  String get avatarTemplateCycling => '自行车';

  @override
  String get avatarTemplateDarts => '飞镖';

  @override
  String get avatarTemplateFootball => '美式橄榄球';

  @override
  String get avatarTemplateGolf => '高尔夫';

  @override
  String get avatarTemplatePingPong => '乒乓球';

  @override
  String get avatarTemplateSkiing => '滑雪';

  @override
  String get avatarTemplateSoccer => '足球';

  @override
  String get avatarTemplateTennis => '网球';

  @override
  String get avatarTemplateVolleyball => '排球';

  @override
  String get avatarTemplateDrums => '鼓';

  @override
  String get avatarTemplateElectricGuitar => '电吉他';

  @override
  String get avatarTemplateGuitar => '吉他';

  @override
  String get avatarTemplateMicrophone => '麦克风';

  @override
  String get avatarTemplatePiano => '钢琴';

  @override
  String get avatarTemplateSaxophone => '萨克斯';

  @override
  String get avatarTemplateViolin => '小提琴';

  @override
  String get avatarTemplateCards => '纸牌';

  @override
  String get avatarTemplateChess => '国际象棋';

  @override
  String get avatarTemplateChessAlt => '国际象棋（替代）';

  @override
  String get avatarTemplateDice => '骰子';

  @override
  String get avatarTemplateDiceAlt => '骰子（替代）';

  @override
  String get avatarTemplateEsports => '电子竞技';

  @override
  String get avatarTemplateSword => '剑';

  @override
  String get avatarTemplateVideoGames => '电子游戏';

  @override
  String get avatarTemplateVideoGamesAlt => '电子游戏（替代）';

  @override
  String get commonDone => '完成';

  @override
  String get commonRename => '重命名';

  @override
  String get calendarHour => '小时';

  @override
  String get calendarMinute => '分钟';

  @override
  String get calendarPasteTaskHere => '在此粘贴任务';

  @override
  String get calendarQuickAddTask => '快速添加任务';

  @override
  String get calendarSplitTaskAt => '拆分任务于';

  @override
  String get calendarAddDayEvent => '添加日程事件';

  @override
  String get calendarZoomOut => '缩小 (Ctrl/Cmd + -)';

  @override
  String get calendarZoomIn => '放大 (Ctrl/Cmd + +)';

  @override
  String get calendarChecklistItem => '清单项目';

  @override
  String get calendarRemoveItem => '移除项目';

  @override
  String get calendarChecklistAddHint => '添加一项';

  @override
  String get calendarAddChecklistItem => '添加清单项目';

  @override
  String get calendarRepeatTimes => '重复次数';

  @override
  String get calendarDayEventHint => '生日、节日或备注';

  @override
  String get calendarOptionalDetails => '可选详情';

  @override
  String get calendarDates => '日期';

  @override
  String get calendarTaskEntryHint => '需要做什么？';

  @override
  String get calendarDescriptionLabel => '描述';

  @override
  String get calendarLocationLabel => '位置';

  @override
  String get calendarSetDeadline => '设置截止时间';

  @override
  String get calendarTaskTitleHint => '任务标题';

  @override
  String get calendarDescriptionOptionalHint => '描述（可选）';

  @override
  String get calendarLocationOptionalHint => '地点（可选）';

  @override
  String get calendarCloseTooltip => '关闭';

  @override
  String get calendarBranch => '分支';

  @override
  String get calendarPickDifferentTask => '为此时段选择其他任务';

  @override
  String get calendarSyncRequest => '请求';

  @override
  String get calendarSyncPush => '推送';

  @override
  String get calendarImportant => '重要';

  @override
  String get calendarUrgent => '紧急';

  @override
  String get calendarClearSchedule => '清除日程';

  @override
  String get calendarEditTaskTooltip => '编辑任务';

  @override
  String get calendarDeleteTaskTooltip => '删除任务';

  @override
  String get calendarBackToChats => '返回聊天';

  @override
  String get calendarBackToLogin => '返回登录';

  @override
  String get calendarRemindersSection => '提醒';

  @override
  String get settingsAutoLoadEmailImages => '自动加载邮件图片';

  @override
  String get settingsAutoLoadEmailImagesDescription => '可能会向发件人泄露您的IP地址';

  @override
  String get settingsAutoDownloadImages => '自动下载图片';

  @override
  String get settingsAutoDownloadImagesDescription => '当此聊天允许自动下载时生效。';

  @override
  String get settingsAutoDownloadVideos => '自动下载视频';

  @override
  String get settingsAutoDownloadVideosDescription => '当此聊天允许自动下载时生效。';

  @override
  String get settingsAutoDownloadDocuments => '自动下载文档';

  @override
  String get settingsAutoDownloadDocumentsDescription => '当此聊天允许自动下载时生效。';

  @override
  String get settingsAutoDownloadArchives => '自动下载压缩包';

  @override
  String get settingsAutoDownloadArchivesDescription => '当此聊天允许自动下载时生效。';

  @override
  String get settingsAutoDownloadScopeAlways => '始终';

  @override
  String get settingsAutoDownloadScopeTrustedContacts => '仅限可信联系人。';

  @override
  String get emailEncryptionBetaLabel => '电子邮件加密';

  @override
  String get emailEncryptionBetaChip => '实验性';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return '已为 $address 开启';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return '已为 $address 关闭';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return '已为 $address 关闭；此设备上已有密钥';
  }

  @override
  String get emailEncryptionBetaEnableAction => '开启';

  @override
  String get emailEncryptionBetaDisableAction => '关闭';

  @override
  String get emailEncryptionBetaWarningTitle => '电子邮件加密';

  @override
  String get emailEncryptionBetaWarningBody =>
      '只有在你了解 OpenPGP 密钥时才开启此功能。这是一次性的密钥设置：如果此设备还没有电子邮件加密密钥，接下来导入或创建的密钥会成为此电子邮件账户的本地自用密钥。请把这视为你为此账户导入自己私钥的唯一机会；一旦自用密钥存在，Axichat 就会使用该密钥，并且不会在这里提供替换。此测试版可能会降低电子邮件使用便利性：加密是机会式的，并非每封外发电子邮件都会加密，而且加密邮件更难在多台设备上使用。每台设备都必须手动导入同一个私钥，否则可能无法读取加密消息。此设置只影响电子邮件发送。常规聊天/XMPP 发送不会使用此 OpenPGP 电子邮件加密，除非你从发送按钮的长按菜单中选择以电子邮件发送，或在该聊天的设置中开启电子邮件发送。如果你想要普通电子邮件体验，请保持关闭。';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      '此设备已为此账户拥有 OpenPGP 电子邮件密钥。开启后将使用这个现有密钥；Axichat 不会在这里提供导入或替换。你稍后可以为未来发送关闭测试版，但这不会删除或更改密钥。此设置只影响电子邮件发送。常规聊天/XMPP 发送不会使用此 OpenPGP 电子邮件加密，除非你从发送按钮的长按菜单中选择以电子邮件发送，或在该聊天的设置中开启电子邮件发送。';

  @override
  String get emailEncryptionBetaChooseActionTitle => '选择密钥设置';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      '这是你为此账户导入自己私钥的唯一机会。请立即导入未加密的 ASCII-armored OpenPGP 私钥，或创建新密钥并保存导出的压缩包。';

  @override
  String get emailEncryptionBetaImportAction => '导入密钥';

  @override
  String get emailEncryptionBetaCreateAction => '创建密钥';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      '请使用未加密的 ASCII-armored OpenPGP 私钥。此测试版不支持受密码短语保护的密钥和二进制 .gpg 密钥。';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      '该压缩包包含多个可能的私钥。导出的压缩包必须正好包含一个默认私钥。';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      '未找到 ASCII-armored OpenPGP 私钥。';

  @override
  String get emailEncryptionBetaImportFailed => '密钥导入失败。此测试版不支持受密码短语保护的密钥。';

  @override
  String get emailEncryptionBetaExportFailed => '密钥导出失败。';

  @override
  String get emailEncryptionBetaSaveFailed => '密钥压缩包未保存。';

  @override
  String get emailEncryptionBetaNoActiveAccount => '请先设置电子邮件，再开启电子邮件加密测试版。';

  @override
  String get emailEncryptionBetaActivationSuccess => '此设备已开启电子邮件加密测试版。';

  @override
  String get emailEncryptionBetaDisableSuccess => '未来新发送将关闭电子邮件加密测试版。';

  @override
  String get emailEncryptionKeyIdentityWarningTitle => '确认密钥身份';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return '此私钥未列出当前电子邮件地址。指纹：$fingerprint。身份：$identities。只有在你确认此密钥属于当前账号后才继续。';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities => '密钥中没有身份';

  @override
  String get contactEmailEncryptionTitle => '电子邮件加密密钥';

  @override
  String get contactEmailEncryptionActive => '有效';

  @override
  String get contactEmailEncryptionInactiveBetaOff => '已保存';

  @override
  String get contactEmailEncryptionNoKey =>
      '添加联系人的公钥，以便在你的电子邮件加密测试版开启时加密未来新邮件。';

  @override
  String get contactEmailEncryptionNoActiveAccount => '请先设置电子邮件，再添加联系人公钥。';

  @override
  String get contactEmailEncryptionAddPublicKey => '添加公钥';

  @override
  String get contactEmailEncryptionReplacePublicKey => '替换公钥';

  @override
  String get contactEmailEncryptionRemovePublicKey => '移除密钥';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return '移除为 $address 保存的公钥？未来新邮件将使用普通 Autocrypt 行为。';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return '指纹：$fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle => '确认联系人密钥';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return '此公钥未列出 $address。指纹：$fingerprint。身份：$identities。只有在你确认此密钥属于该联系人后才继续。';
  }

  @override
  String get contactEmailEncryptionImportSuccess => '联系人公钥已保存。';

  @override
  String get contactEmailEncryptionRemoveSuccess => '联系人公钥已移除。';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      '请使用一个未加密的 ASCII-armored OpenPGP 公钥文件。';

  @override
  String get contactEmailEncryptionImportFailed => '联系人公钥导入失败。';

  @override
  String get contactEmailEncryptionRemoveFailed => '联系人公钥移除失败。';

  @override
  String get emailContactsImportTitle => '导入联系人';

  @override
  String get historyCorrectAccountAddress => '更正地址并重新登录。已有会话将保留在原账户中。';

  @override
  String get historyEmailWindow => '收件箱按批次检查，已发送邮件按同一时间范围检查。';

  @override
  String get historyImportPaused => '导入已暂停。';

  @override
  String get historyChooseSentFolder =>
      '请选择此账户保存已发送邮件的文件夹。Axichat 只在一个文件夹中查找已发送邮件，之后可以更改。';

  @override
  String get historyIndexingSent => '正在检查已发送邮件的日期';

  @override
  String get historyImportingSent => '正在导入已发送邮件';

  @override
  String get historyWindowComplete => '此时间段已处理完毕';

  @override
  String historyInboxCount(int n, int limit) {
    return '收件箱已检查 $n 封，上限 $limit 封';
  }

  @override
  String historySentCount(int n, int total) {
    return '已发送邮件已检查 $n 封，共 $total 封';
  }

  @override
  String historySentSince(String date) {
    return '从 $date 起的发件记录';
  }

  @override
  String historyAddedCount(int n) {
    return '已导入 $n 条消息';
  }

  @override
  String historyUnplacedCount(int n) {
    return '已跳过 $n 封邮件';
  }

  @override
  String get historyImportTitle => '导入消息历史';

  @override
  String get historyImportDescription => '选择账户和要检查的旧条目数，从最近可用的条目开始。';

  @override
  String get historyImportLimit => '每次导入的消息数';

  @override
  String get historyImportUnavailable => '账户不可用';

  @override
  String get historyImportQueued => '等待开始';

  @override
  String get historyImportChecking => '正在检查服务器';

  @override
  String get historyImportSaving => '正在将消息保存到此设备';

  @override
  String get historyImportMore => '还有更早的记录';

  @override
  String get historyImportEmpty => '未找到更早的条目';

  @override
  String get historyImportExhausted => '已到达存档开头';

  @override
  String get historyImportFailed => '导入中断。你可以从上次保存的页面重试。';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return '已检查 $checked 条（最多 $limit 条）· 已添加 $added 条';
  }

  @override
  String get emailHistoryImportTitle => '导入邮件历史';

  @override
  String get emailHistoryImportBannerBody =>
      '如果这个邮箱已有邮件，请将它们导入到此设备。导入完成前请保持应用打开。大型邮箱可能需要一些时间。';

  @override
  String get emailHistoryImportBannerAction => '导入';

  @override
  String get emailHistoryImportBannerRetry => '重试';

  @override
  String get emailHistoryImportBannerDismiss => '暂不';

  @override
  String get emailHistoryImportCompletedTitle => '邮件历史检查完成';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat 已完成旧邮件检查，并添加了可用邮件。如果你仍觉得缺少邮件，可以在“$location”中再次运行。';
  }

  @override
  String get emailHistoryImportFailedTitle => '邮件导入未完成';

  @override
  String get emailHistoryImportFailedBody => '导入无法完成。请检查连接，保持应用打开，然后重试。';

  @override
  String get emailHistoryImportStartedMessage => '邮件历史导入已开始。';

  @override
  String get emailHistoryImportFailedMessage => '无法开始导入邮件历史。';

  @override
  String get emailContactsImportSubtitle =>
      'Gmail、Outlook、Yahoo 的 CSV 或 vCard。';

  @override
  String get emailContactsImportFileAccessError => '无法访问所选文件。';

  @override
  String get emailContactsImportAction => '导入';

  @override
  String get emailContactsImportFormatLabel => '格式';

  @override
  String get emailContactsImportFileLabel => '文件';

  @override
  String get emailContactsImportNoFile => '未选择文件';

  @override
  String get emailContactsImportChooseFile => '选择文件';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => '通用 CSV';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts => '未找到有效联系人。';

  @override
  String get emailContactsImportAccountRequired => '请先配置邮箱，再导入联系人。';

  @override
  String get emailContactsImportEmptyFile => '所选文件为空。';

  @override
  String get emailContactsImportReadFailure => '无法读取该文件。';

  @override
  String get emailContactsImportFileTooLarge => '该文件过大，无法导入。';

  @override
  String get emailContactsImportUnsupportedFile => '不支持的文件类型。';

  @override
  String get emailContactsImportNoContacts => '该文件中未找到联系人。';

  @override
  String get emailContactsImportTooManyContacts => '该文件包含的联系人过多，无法导入。';

  @override
  String get emailContactsImportFailed => '导入失败。';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return '已导入 $imported 个联系人。重复 $duplicates 个，无效 $invalid 个，失败 $failed 个。';
  }

  @override
  String get fanOutErrorNoRecipients => '请至少选择一个收件人。';

  @override
  String get fanOutErrorResolveFailed => '无法解析收件人。';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return '收件人过多（最多 $max）。';
  }

  @override
  String get fanOutErrorEmptyMessage => '发送前请添加消息或附件。';

  @override
  String get emailForwardingGuideTitle => '转发现有邮件';

  @override
  String get emailForwardingGuideSubtitle => '从 Gmail、Outlook 或任何服务商转发邮件。';

  @override
  String get emailForwardingWelcomeTitle => '欢迎使用 Axichat';

  @override
  String get emailForwardingGuideIntro =>
      '在 Axichat 地址接收转发的邮件。转发不会同步原邮箱，也不能使用原地址发送邮件。';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle => '设置邮件转发';

  @override
  String get emailForwardingGuideAddressHint => '在你的服务商转发设置中填写此地址。';

  @override
  String get emailForwardingGuideAddressFallback => '你的 Axichat 地址会显示在这里。';

  @override
  String get emailForwardingGuideLinksTitle =>
      '此操作需要在你现有的邮箱客户端中完成。你的服务商应提供说明。如果你使用 Gmail 或 Outlook，以下是它们的指南：';

  @override
  String get emailForwardingGuideLinksSubtitle => '请在你的服务商帮助文档中查找，或从这里开始：';

  @override
  String get emailForwardingWelcomeSetupFrom => '设置转发来源：';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      '如果你使用其他服务商，他们的网站也应该提供相关说明。';

  @override
  String get emailForwardingGuideNotificationsTitle => '消息通知';

  @override
  String get emailForwardingGuideSettingsHint => '稍后可在设置中完成。';

  @override
  String get emailForwardingGuideSkipLabel => '暂时跳过';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => '选择要添加的文本';

  @override
  String get notificationChannelMessages => '消息';

  @override
  String get notificationNewMessageTitle => '新消息';

  @override
  String get notificationNewEmailTitle => '新邮件';

  @override
  String get notificationOpenAction => '打开通知';

  @override
  String get notificationAttachmentLabel => '附件';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return '附件：$filename';
  }

  @override
  String get notificationReactionFallback => '新反应';

  @override
  String notificationReactionLabel(String reaction) {
    return '反应：$reaction';
  }

  @override
  String get notificationWebxdcFallback => '新更新';

  @override
  String get notificationBackgroundConnectionDisabledTitle => '后台连接已禁用';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android 阻止了 Axichat 的消息服务。请重新启用悬浮窗和电池优化权限以恢复后台消息。';

  @override
  String get calendarReminderDeadlineNow => '截止现在';

  @override
  String calendarReminderDueIn(Object duration) {
    return '$duration后到期';
  }

  @override
  String get calendarReminderStartingNow => '现在开始';

  @override
  String calendarReminderStartsIn(Object duration) {
    return '$duration后开始';
  }

  @override
  String get calendarReminderHappeningToday => '今天发生';

  @override
  String calendarReminderIn(Object duration) {
    return '$duration后';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天',
      one: '$count 天',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小时',
      one: '$count 小时',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟',
      one: '$count 分钟',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => '导出日历';

  @override
  String get calendarBackupCalendar => '备份日历';

  @override
  String get calendarImportCalendar => '导入日历';

  @override
  String get calendarSyncStatusSyncing => '同步中...';

  @override
  String get calendarSyncStatusFailed => '同步失败';

  @override
  String get calendarSyncStatusSynced => '已同步';

  @override
  String get calendarSyncStatusIdle => '尚未同步';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return '在 $time 拆分任务';
  }

  @override
  String get calendarSplitSelectTime => '选择拆分时间';

  @override
  String get calendarTaskMarkIncomplete => '标记为未完成';

  @override
  String get calendarTaskCompleteAction => '完成';

  @override
  String get calendarTaskMarkComplete => '标记为完成';

  @override
  String get calendarTaskRemoveImportant => '移除重要标记';

  @override
  String get calendarTaskMarkImportant => '标记为重要';

  @override
  String get calendarTaskRemoveUrgent => '移除紧急标记';

  @override
  String get calendarTaskMarkUrgent => '标记为紧急';

  @override
  String get calendarDeselectTask => '取消选择任务';

  @override
  String get calendarAddTaskToSelection => '将任务加入选择';

  @override
  String get calendarSelectTask => '选择任务';

  @override
  String get calendarDeselectAllRepeats => '取消选择所有重复项';

  @override
  String get calendarAddAllRepeats => '添加所有重复项';

  @override
  String get calendarSelectAllRepeats => '选择所有重复项';

  @override
  String get calendarAddToSelection => '加入选择';

  @override
  String get calendarSelectAllTasks => '选择所有任务';

  @override
  String get calendarExitSelectionMode => '退出选择模式';

  @override
  String get calendarSplitTask => '拆分任务';

  @override
  String get calendarCopyTemplate => '复制模板';

  @override
  String calendarTaskAddedMessage(Object title) {
    return '已添加任务“$title”';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 个任务已添加',
      one: '# 个任务已添加',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return '已移除任务“$title”';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 个任务已移除',
      one: '# 个任务已移除',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => '任务已移除';

  @override
  String get calendarDeadlinePlaceholder => '设置截止时间（可选）';

  @override
  String get calendarTaskDescriptionHint => '描述（可选）';

  @override
  String get calendarTaskLocationHint => '地点（可选）';

  @override
  String get calendarPickDateLabel => '选择日期';

  @override
  String get calendarPickTimeLabel => '选择时间';

  @override
  String get calendarReminderLabel => '提醒';

  @override
  String get calendarEditDayEventTitle => '编辑全天事件';

  @override
  String get calendarNewDayEventTitle => '新建全天事件';

  @override
  String get commonAdd => '添加';

  @override
  String get commonTitle => '标题';

  @override
  String get calendarShareUnavailable => '日历共享不可用。';

  @override
  String get calendarShareAvailability => '共享可用时间';

  @override
  String get calendarShortcutUndo => 'Ctrl/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Ctrl/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip（$shortcut）';
  }

  @override
  String get calendarDragCanceled => '拖动已取消';

  @override
  String get calendarDensity => '日历密度';

  @override
  String get calendarZoomLabelCompact => '紧凑';

  @override
  String get calendarZoomLabelComfort => '舒适';

  @override
  String get calendarZoomLabelExpanded => '扩展';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '$minutes 分钟';
  }

  @override
  String get calendarGuestModeNotice => '访客模式 - 任务仅保存在此设备本地';

  @override
  String get calendarGuestTryAction => '试用访客日历';

  @override
  String get calendarGuestSignUpToSync => '注册以同步';

  @override
  String get calendarGuestExportNoData => '没有可导出的日历数据。';

  @override
  String get calendarGuestExportTitle => '导出访客日历';

  @override
  String get calendarGuestExportShareSubject => 'Axichat 访客日历导出';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Axichat 访客日历导出（$format）';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return '导出日历失败：$error';
  }

  @override
  String get calendarGuestImportTitle => '导入日历';

  @override
  String get calendarGuestImportWarningMessage => '导入将合并数据并覆盖当前日历中匹配的条目。继续？';

  @override
  String get calendarGuestImportConfirmLabel => '导入';

  @override
  String get calendarGuestImportFileAccessError => '无法访问所选文件。';

  @override
  String get calendarGuestImportNoData => '所选文件中未检测到日历数据。';

  @override
  String get calendarGuestImportFailed => '导入未能应用更改。';

  @override
  String get calendarGuestImportSuccess => '已导入日历数据。';

  @override
  String get calendarGuestImportNoTasks => '所选文件中未检测到任务。';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 个任务',
      one: '# 个任务',
    );
    return '已导入 $_temp0。';
  }

  @override
  String calendarGuestImportError(Object error) {
    return '导入失败：$error';
  }

  @override
  String get blocklistEmpty => '未屏蔽任何人';

  @override
  String get chatMessageSubjectLabel => '主题';

  @override
  String get chatMessageRecipientsLabel => '收件人';

  @override
  String get chatMessageAlsoSentToLabel => '也发送给';

  @override
  String chatMessageFromLabel(Object sender) {
    return '来自 $sender';
  }

  @override
  String get chatMessageReactionsLabel => '回应';

  @override
  String get commonClearSelection => '清除选择';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个',
      one: '$count 个',
    );
    return '已选择 $_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'OMEMO 设备指纹';

  @override
  String get profileFingerprintUnavailable => '指纹不可用';

  @override
  String get axiVersionCurrentFeatures => '当前功能：';

  @override
  String get axiVersionCurrentFeaturesList => '消息、在线状态';

  @override
  String get axiVersionComingNext => '即将推出：';

  @override
  String get axiVersionComingNextList => '群聊、多媒体';

  @override
  String get commonMoreOptions => '更多选项';

  @override
  String get commonAreYouSure => '确定吗？';

  @override
  String get commonAll => '全部';

  @override
  String get languageSystem => '系统';

  @override
  String get languageEnglish => '英语';

  @override
  String get languageGerman => '德语';

  @override
  String get languageSpanish => '西班牙语';

  @override
  String get languageFrench => '法语';

  @override
  String get languageChineseSimplified => '简体中文';

  @override
  String get languageChineseHongKong => '繁體中文（香港）';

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
  String get transferStageSelecting => '选择保存位置';

  @override
  String get transferStageReading => '正在读取';

  @override
  String get transferStageDecoding => '正在解码';

  @override
  String get transferStagePreparing => '正在准备';

  @override
  String get transferStageEncoding => '正在编码';

  @override
  String get transferStageWriting => '正在写入';

  @override
  String get transferCancelled => '已取消';

  @override
  String get transferSaved => '已保存';

  @override
  String get transferReplaceTitle => '替换现有文件？';

  @override
  String transferReplaceMessage(String path) {
    return '替换后，此文件的原有内容将永久丢失。\n$path';
  }

  @override
  String get transferReplace => '替换';

  @override
  String get transferOpenFolder => '打开文件夹';

  @override
  String get transferOpenFailed => '无法打开已保存的文件或文件夹。';

  @override
  String transferOpenInFiles(String filename) {
    return '请在“文件”应用中打开。\n$filename';
  }

  @override
  String get transferFailed => '无法保存';

  @override
  String get calendarImportFormatsDescription =>
      '导入 .ics 日历或恢复 Axichat .json 备份。';

  @override
  String get calendarExportIcsDescription => '用于其他日历应用。';

  @override
  String get calendarBackupJsonDescription => '更完整的 Axichat 备份，可在此恢复。';

  @override
  String get calendarTransferNoDataExport => '没有可导出的日历数据。';

  @override
  String get calendarTransferExportSubject => 'Axichat 日历导出';

  @override
  String calendarTransferExportText(String format) {
    return 'Axichat 日历导出（$format）';
  }

  @override
  String get calendarTransferExportReady => '导出已保存。';

  @override
  String calendarTransferExportFailed(String error) {
    return '日历导出失败：$error';
  }

  @override
  String get calendarTransferImportWarning =>
      '导入会添加新项目，并将已保存的更改应用于匹配的项目。匹配的项目可能会被更新或移除。';

  @override
  String get calendarTransferImportConfirm => '导入';

  @override
  String get calendarTransferFileAccessFailed => '无法访问所选文件。';

  @override
  String get calendarTransferNoDataImport => '所选文件中未检测到日历数据。';

  @override
  String get calendarTransferImportFailed => '导入未能应用更改。';

  @override
  String get calendarTransferImportSuccess => '已导入日历数据。';

  @override
  String get calendarTransferNoTasksDetected => '所选文件中未检测到任务。';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    return '已导入 $count 项任务。';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return '导入失败：$error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => '可用时间窗口';

  @override
  String get calendarAvailabilityWindowsSubtitle => '定义你想分享的时间范围。';

  @override
  String get calendarAvailabilityWindowsLabel => '窗口';

  @override
  String get calendarAvailabilityNoWindows => '暂无窗口。';

  @override
  String get calendarAvailabilityWindowLabel => '窗口';

  @override
  String get calendarAvailabilitySummaryLabel => '摘要';

  @override
  String get calendarAvailabilitySummaryHint => '可选标签';

  @override
  String get calendarAvailabilityNotesLabel => '备注';

  @override
  String get calendarAvailabilityNotesHint => '可选详情';

  @override
  String get calendarAvailabilityAddWindow => '添加窗口';

  @override
  String get calendarAvailabilitySaveWindows => '保存窗口';

  @override
  String get calendarAvailabilityEmptyWindowsError => '请至少添加一个可用时间窗口。';

  @override
  String get calendarAvailabilityInvalidRangeError => '保存前请检查时间范围。';

  @override
  String get calendarTaskShareTitle => '分享任务';

  @override
  String get calendarTaskShareSubtitle => '将此任务发送到聊天。';

  @override
  String get calendarTaskShareTarget => '分享给';

  @override
  String get calendarTaskShareMissingChats => '没有可用的聊天。';

  @override
  String get calendarTaskShareMissingRecipient => '请选择要分享的聊天。';

  @override
  String get calendarTaskShareServiceUnavailable => '日历共享不可用。';

  @override
  String get calendarTaskShareSendFailed => '分享任务失败。';

  @override
  String get calendarTaskShareSuccess => '任务已分享。';

  @override
  String get commonTimeJustNow => '刚刚';

  @override
  String commonTimeMinutesAgo(int count) {
    return '$count 分钟前';
  }

  @override
  String commonTimeHoursAgo(int count) {
    return '$count 小时前';
  }

  @override
  String commonTimeDaysAgo(int count) {
    return '$count 天前';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    return '$count 周前';
  }

  @override
  String get commonTimeMonthsAgo => '数月前';

  @override
  String get connectivityStatusConnected => '已连接';

  @override
  String get connectivityStatusConnecting => '正在连接...';

  @override
  String get connectivityStatusNotConnected => '未连接。';

  @override
  String get connectivityStatusFailed => '连接失败。';

  @override
  String get commonShare => '分享';

  @override
  String get commonRecipients => '收件人';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => '所有者';

  @override
  String commonDurationMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String commonDurationHours(int count) {
    return '$count 小时';
  }

  @override
  String commonDurationMinutesShort(int count) {
    return '$count分';
  }

  @override
  String commonDurationHoursShort(int count) {
    return '$count小时';
  }

  @override
  String commonDateTimeLabel(String date, String time) {
    return '$date · $time';
  }

  @override
  String get calendarAvailabilityShareTitle => '分享可用性';

  @override
  String get calendarAvailabilityShareSubtitle => '选择范围，编辑空闲/忙碌，然后分享。';

  @override
  String get calendarAvailabilityShareChatSubtitle => '选择范围，编辑空闲/忙碌，然后在此聊天中分享。';

  @override
  String get calendarAvailabilityShareRangeLabel => '范围';

  @override
  String get calendarAvailabilityShareEditHint => '点击可拆分，拖动可调整大小，或切换空闲/忙碌。';

  @override
  String get calendarAvailabilityShareSavePreset => '保存为预设';

  @override
  String get calendarAvailabilitySharePresetNameTitle => '保存空闲/忙碌表';

  @override
  String get calendarAvailabilitySharePresetNameLabel => '名称';

  @override
  String get calendarAvailabilitySharePresetNameHint => '团队时间';

  @override
  String get calendarAvailabilitySharePresetNameMissing => '输入名称以保存此表。';

  @override
  String get calendarAvailabilityShareInvalidRange => '请选择有效范围进行分享。';

  @override
  String get calendarAvailabilityShareMissingJid => '日历共享不可用。';

  @override
  String get calendarAvailabilityShareRecipientsRequired => '请至少选择一个收件人。';

  @override
  String get calendarAvailabilityShareMissingChats => '没有可用的聊天。';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable => '无法将可用性发送到笔记。';

  @override
  String get calendarAvailabilityShareSuccess => '可用性已分享。';

  @override
  String get calendarAvailabilityShareFailed => '分享可用性失败。';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      '无法解析此日历的时区。未发送任何内容。';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime => '只能使用绝对日期和时间分享可用性。';

  @override
  String get calendarAvailabilitySharePartialFailure => '部分分享未发送成功。';

  @override
  String get calendarAvailabilitySharePresetLabel => '最近的表';

  @override
  String get calendarAvailabilitySharePresetEmpty => '暂无最近的表。';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return '已分享 $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty => '暂无可用时间段。';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return '以及另外 $count 个';
  }

  @override
  String get calendarTaskTitleRequired => '请先输入任务标题再继续。';

  @override
  String calendarTaskTitleTooLong(int max) {
    return '任务标题过长。请使用少于 $max 个字符。';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return '任务标题限制为 $max 个字符。请缩短此文本或在保存前将细节移至描述中。';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit 个字符';
  }

  @override
  String get axiVersionWelcomeTitle => '欢迎使用 Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle => '日历同步';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      '日历快照不可用。请从另一台设备导出日历 JSON 并在此导入以恢复。';

  @override
  String get calendarSyncWarningArchiveTitle => '日历同步';

  @override
  String get calendarSyncWarningArchiveMessage => '日历历史同步未完成。Axichat 会自动重试。';

  @override
  String commonLabelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => '请求的时间';

  @override
  String get calendarAvailabilityShareFallback => '已共享可用时间';

  @override
  String get calendarAvailabilityRequestFallback => '可用时间请求';

  @override
  String get calendarAvailabilityResponseAcceptedFallback => '可用时间已接受';

  @override
  String get calendarAvailabilityResponseDeclinedFallback => '可用时间已拒绝';

  @override
  String get calendarFreeBusyFree => '空闲';

  @override
  String get calendarFreeBusyBusy => '忙碌';

  @override
  String get calendarFreeBusyTentative => '暂定';

  @override
  String get calendarFreeBusyEditTitle => '编辑可用性';

  @override
  String get calendarFreeBusyEditSubtitle => '调整时间范围和状态。';

  @override
  String get calendarFreeBusyToggleLabel => '空闲/忙碌';

  @override
  String get calendarFreeBusySplitLabel => '拆分';

  @override
  String get calendarFreeBusySplitTooltip => '拆分片段';

  @override
  String get calendarFreeBusyMarkFree => '标记为空闲';

  @override
  String get calendarFreeBusyMarkBusy => '标记为忙碌';

  @override
  String get calendarFreeBusyRangeLabel => '范围';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday $day日';
  }

  @override
  String get calendarFragmentChecklistLabel => '清单';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return '清单: $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return '清单: $summary，以及另外 $count 个';
  }

  @override
  String get calendarFragmentRemindersLabel => '提醒';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return '开始: $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return '截止: $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return '提醒: $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => '未命名事件';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (日间事件: $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (窗口: $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => '关键路径';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return '关键路径: $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total 已完成';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (关键路径: $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (可用性: $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return '可用性: $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count 更多';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value%';
  }

  @override
  String get commonStart => '开始';

  @override
  String get commonEnd => '结束';

  @override
  String get commonSelectStart => '选择开始';

  @override
  String get commonSelectEnd => '选择结束';

  @override
  String get commonTimeLabel => '时间';

  @override
  String get commonListSeparator => '，';

  @override
  String get commonClauseSeparator => '；';

  @override
  String get commonSentenceSeparator => '。';

  @override
  String get commonSentenceTerminator => '。';

  @override
  String commonListAnd(String head, String tail) {
    return '$head和$tail';
  }

  @override
  String get calendarAlarmsTitle => '闹钟';

  @override
  String get calendarAlarmsHelper => '提醒会导出为显示闹钟。';

  @override
  String get calendarAlarmsEmpty => '还没有闹钟';

  @override
  String get calendarAlarmAddTooltip => '添加闹钟';

  @override
  String get calendarAlarmRemoveTooltip => '移除闹钟';

  @override
  String calendarAlarmItemLabel(int index) {
    return '闹钟 $index';
  }

  @override
  String get calendarAlarmActionLabel => '操作';

  @override
  String get calendarAlarmActionDisplay => '显示';

  @override
  String get calendarAlarmActionAudio => '音频';

  @override
  String get calendarAlarmActionEmail => '邮件';

  @override
  String get calendarAlarmActionProcedure => '过程';

  @override
  String get calendarAlarmActionProcedureHelper => '不导入过程闹钟操作。';

  @override
  String get calendarAlarmTriggerLabel => '触发';

  @override
  String get calendarAlarmTriggerRelative => '相对';

  @override
  String get calendarAlarmTriggerAbsolute => '绝对';

  @override
  String get calendarAlarmAbsolutePlaceholder => '选择日期和时间';

  @override
  String get calendarAlarmRelativeToLabel => '相对于';

  @override
  String get calendarAlarmRelativeToStart => '开始';

  @override
  String get calendarAlarmRelativeToEnd => '结束';

  @override
  String get calendarAlarmDirectionLabel => '方向';

  @override
  String get calendarAlarmDirectionBefore => '之前';

  @override
  String get calendarAlarmDirectionAfter => '之后';

  @override
  String get calendarAlarmOffsetLabel => '偏移';

  @override
  String get calendarAlarmOffsetHint => '数量';

  @override
  String get calendarAlarmRepeatLabel => '重复';

  @override
  String get calendarAlarmRepeatCountHint => '次数';

  @override
  String get calendarAlarmRepeatEveryLabel => '每';

  @override
  String get calendarAlarmRecipientsLabel => '收件人';

  @override
  String get calendarAlarmRecipientAddressHint => '添加邮箱';

  @override
  String get calendarAlarmRecipientNameHint => '名称（可选）';

  @override
  String get calendarAlarmRecipientRemoveTooltip => '移除收件人';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => '已确认';

  @override
  String get calendarAlarmUnitMinutes => '分钟';

  @override
  String get calendarAlarmUnitHours => '小时';

  @override
  String get calendarAlarmUnitDays => '天';

  @override
  String get calendarAlarmUnitWeeks => '周';

  @override
  String get taskShareTitleFallback => '未命名任务';

  @override
  String taskShareTitleLabel(String title) {
    return '任务 \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return '任务 \"$title\"（$qualifiers）';
  }

  @override
  String get taskShareQualifierDone => '完成';

  @override
  String get taskSharePriorityImportant => '重要';

  @override
  String get taskSharePriorityUrgent => '紧急';

  @override
  String get taskSharePriorityCritical => '关键';

  @override
  String taskShareLocationClause(String location) {
    return ' 在$location';
  }

  @override
  String get taskShareScheduleNoTime => ' 无固定时间';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' 于$date $startTime到$endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' 从$startDateTime到$endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' 于$date $time持续$duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' 于$date $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' 结束于$dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' 每隔一天';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count天',
      one: '天',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count个工作日',
      one: '个工作日',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count周',
      one: '周',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count个月',
      one: '个月',
    );
    return ' 每$_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' 每隔一年';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count年',
      one: '年',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' 在$days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' 直到$date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' 共$count次';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return '，截止到$dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' 备注：$notes。';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' 变更：$changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return '移到$dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return '持续$duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return '结束于$dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return '优先级$priority';
  }

  @override
  String get taskShareOverrideCancelled => '已取消';

  @override
  String get taskShareOverrideDone => '完成';

  @override
  String taskShareOverrideRenameTo(String title) {
    return '重命名为\"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return '备注\"$notes\"';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return '位置\"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => '无变更';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return '在$dateTime：$actions';
  }

  @override
  String get calendarTaskCopiedToClipboard => '任务已复制到剪贴板';

  @override
  String get calendarTaskSplitRequiresSchedule => '任务必须已安排才能拆分。';

  @override
  String get calendarTaskSplitTooShort => '任务太短，无法拆分。';

  @override
  String get calendarTaskSplitUnable => '无法在该时间拆分任务。';

  @override
  String get calendarDayEventsLabel => '当天事件';

  @override
  String get calendarCompletedLabel => '已完成';

  @override
  String get calendarDeadlineDueToday => '今天到期';

  @override
  String get calendarDeadlineDueTomorrow => '明天到期';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_renwu';

  @override
  String get chatTaskViewTitle => '任务详情';

  @override
  String get chatTaskViewSubtitle => '日历附件。';

  @override
  String get chatTaskViewPreviewLabel => '预览';

  @override
  String get chatTaskViewActionsLabel => '任务操作';

  @override
  String get chatTaskViewCopyLabel => '复制到日历';

  @override
  String get chatTaskCopyTitle => '复制任务';

  @override
  String get chatTaskCopySubtitle => '选择要接收的日历。';

  @override
  String get chatTaskCopyPreviewLabel => '预览';

  @override
  String get chatTaskCopyCalendarsLabel => '日历';

  @override
  String get chatTaskCopyPersonalLabel => '添加到个人日历';

  @override
  String get chatTaskCopyChatLabel => '添加到聊天日历';

  @override
  String get chatTaskCopyConfirmLabel => '复制';

  @override
  String get chatTaskCopyMissingSelectionMessage => '至少选择一个日历。';

  @override
  String get chatCriticalPathCopyTitle => '复制关键路径';

  @override
  String get chatCriticalPathCopySubtitle => '选择要接收的日历。';

  @override
  String get chatCriticalPathCopyPreviewLabel => '预览';

  @override
  String get chatCriticalPathCopyCalendarsLabel => '日历';

  @override
  String get chatCriticalPathCopyPersonalLabel => '添加到个人日历';

  @override
  String get chatCriticalPathCopyChatLabel => '添加到聊天日历';

  @override
  String get chatCriticalPathCopyConfirmLabel => '复制';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage => '至少选择一个日历。';

  @override
  String get chatCriticalPathCopyUnavailableMessage => '日历不可用。';

  @override
  String get chatCriticalPathCopySuccessMessage => '关键路径已复制。';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => '显示的消息';

  @override
  String get chatFilterDirectOnlyLabel => '仅直接';

  @override
  String get chatFilterAllLabel => '全部';

  @override
  String get calendarFragmentTaskLabel => '任务';

  @override
  String get calendarFragmentDayEventLabel => '全天事件';

  @override
  String get calendarFragmentFreeBusyLabel => '空闲/忙碌';

  @override
  String get calendarFragmentAvailabilityLabel => '可用性';

  @override
  String get calendarFragmentScheduledLabel => '已安排';

  @override
  String get calendarFragmentDueLabel => '截止';

  @override
  String get calendarFragmentUntitledLabel => '未命名';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '还有$count项',
      one: '还有1项',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => '：';

  @override
  String get commonUnknownLabel => '未知';

  @override
  String get commonYesLabel => '是';

  @override
  String get commonNoLabel => '否';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => '发送者地址';

  @override
  String get chatMessageEncrypted => '已加密消息';

  @override
  String get chatMessageUnencrypted => '未加密消息';

  @override
  String get chatMessageDetailsMetadataLabel => '消息元数据';

  @override
  String get chatMessageDetailsHeadersLabel => '原始头信息';

  @override
  String get chatMessageDetailsHeadersActionLabel => '查看头信息';

  @override
  String get chatMessageDetailsHeadersNote => '头信息来自原始 RFC822 消息。';

  @override
  String get chatMessageDetailsHeadersLoadingLabel => '正在加载头信息...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel => '头信息不可用。';

  @override
  String get chatMessageDetailsDebugDumpLabel => 'Delta 调试转储';

  @override
  String get chatMessageDetailsDebugDumpActionLabel => '查看调试转储';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      '显示 Axichat 存储的字段以及 Delta 解析后的消息负载。这不是完整的原始 MIME 源。';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel => '正在加载调试转储...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel => '调试转储不可用。';

  @override
  String get chatMessageDetailsStanzaIdLabel => '消息节 ID';

  @override
  String get chatMessageDetailsOriginIdLabel => '来源 ID';

  @override
  String get chatMessageDetailsOccupantIdLabel => '成员 ID';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'Delta 账户 ID';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'Delta 消息 ID';

  @override
  String get chatMessageDetailsLocalIdLabel => '本地消息 ID';

  @override
  String get chatCalendarFragmentShareDeniedMessage => '你的角色无法使用此房间的日历卡片。';

  @override
  String get chatAvailabilityRequestAccountMissingMessage => '当前无法使用可用性请求。';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage => '邮件聊天不支持可用性。';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage => '可用性请求时间无效。';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage => '日历不可用。';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      '聊天日历不可用。';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => '请求的时间';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => '抄送';

  @override
  String get chatEmailDeliveryInfoLabel => '邮件投递方式';

  @override
  String get chatInviteRoomFallbackLabel => '群聊';

  @override
  String get chatInviteBodyLabel => '你已被邀请加入群聊';

  @override
  String get chatInviteRevokedLabel => '邀请已撤销';

  @override
  String get chatInviteAcceptedLabel => '邀请已接受';

  @override
  String chatInviteActionLabel(String roomName) {
    return '加入“$roomName”';
  }

  @override
  String get chatInviteActionFallbackLabel => '加入';

  @override
  String get chatInviteConfirmTitle => '接受邀请？';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return '加入“$roomName”？';
  }

  @override
  String get chatInviteConfirmLabel => '接受';

  @override
  String get chatChooseTextToAddHint => '选择要发送到日历的消息内容，或先编辑它。';

  @override
  String get chatAttachmentAutoDownloadLabel => '自动下载附件';

  @override
  String get chatAttachmentAutoDownloadHintOn => '此聊天中的附件将自动下载。';

  @override
  String get chatAttachmentAutoDownloadHintOff => '附件会被阻止，直到你批准为止。';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 $filename（$size）';
  }

  @override
  String get chatAttachmentFallbackLabel => '附件';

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
  String get chatAttachmentTooLargeMessageDefault => '附件超过服务器限制。';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return '附件超过服务器限制（$limit）。';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label：\"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => '未读';

  @override
  String get chatEmailEncryptionStatusLabel => '电子邮件已端到端加密。';

  @override
  String get messageErrorServiceUnavailableTooltip => '服务出现暂时性问题。';

  @override
  String get messageErrorServiceUnavailable => '服务不可用';

  @override
  String get messageErrorServerNotFound => '未找到服务器';

  @override
  String get messageErrorServerTimeout => '服务器超时';

  @override
  String get messageErrorUnknown => '未知错误';

  @override
  String get messageErrorNotEncryptedForDevice => '未为此设备加密';

  @override
  String get messageErrorMalformedKey => '加密密钥格式错误';

  @override
  String get messageErrorUnknownSignedPrekey => '未知的已签名预密钥';

  @override
  String get messageErrorNoDeviceSession => '没有设备会话';

  @override
  String get messageErrorSkippingTooManyKeys => '跳过的密钥过多';

  @override
  String get messageErrorInvalidHmac => '无效的 HMAC';

  @override
  String get messageErrorMalformedCiphertext => '密文格式错误';

  @override
  String get messageErrorNoKeyMaterial => '缺少密钥材料';

  @override
  String get messageErrorNoDecryptionKey => '缺少解密密钥';

  @override
  String get messageErrorInvalidKex => '无效的密钥交换';

  @override
  String get messageErrorUnknownOmemo => '未知的 OMEMO 错误';

  @override
  String get messageErrorInvalidAffixElements => '无效的附加元素';

  @override
  String get messageErrorEmptyDeviceList => '设备列表为空';

  @override
  String get messageErrorOmemoUnsupported => '不支持 OMEMO';

  @override
  String get messageErrorEncryptionFailure => '加密失败';

  @override
  String get messageErrorInvalidEnvelope => '无效的信封';

  @override
  String get messageErrorFileDownloadFailure => '文件下载失败';

  @override
  String get messageErrorFileUploadFailure => '文件上传失败';

  @override
  String get messageErrorFileDecryptionFailure => '文件解密失败';

  @override
  String get messageErrorFileEncryptionFailure => '文件加密失败';

  @override
  String get messageErrorPlaintextFileInOmemo => 'OMEMO 消息包含明文文件';

  @override
  String get chatEmailDeliveryFailed => '邮件发送失败';

  @override
  String get chatXmppDeliveryFailed => 'XMPP 发送失败';

  @override
  String get chatDeliveryKnownXmpp => '此联系人使用 XMPP。请尝试通过 XMPP 发送。';

  @override
  String get chatDeliveryTryXmpp => '如果此联系人使用 XMPP，请尝试通过 XMPP 发送。';

  @override
  String get chatDeliveryKnownEmail => '此联系人使用电子邮件。请尝试发送邮件。';

  @override
  String get chatDeliveryTryEmail => '如果此联系人可以通过此地址接收邮件，请尝试发送邮件。';

  @override
  String get messageErrorEmailSendFailure => '邮件发送失败';

  @override
  String get messageErrorEmailAttachmentTooLarge => '邮件附件过大';

  @override
  String get messageErrorEmailRecipientRejected => '邮件收件人被拒绝';

  @override
  String get messageErrorEmailAuthenticationFailed => '邮件认证失败';

  @override
  String get messageErrorEmailBounced => '邮件被退回';

  @override
  String get messageErrorEmailThrottled => '邮件发送受限';

  @override
  String get messageErrorNotDelivered => '未送达';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat 无法发布此设备的加密密钥。请重新连接后重试。';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      '此收件人没有发布可用的加密设备。他们可能需要打开支持 OMEMO 的客户端。';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      '暂时无法获取收件人的加密密钥。请稍后重试。';

  @override
  String get messageErrorOmemoUntrustedDevice => '收件人有一台不受信任的加密设备。';

  @override
  String get messageErrorOmemoCompromisedDevice => '收件人有一台被标记为已泄露的设备。';

  @override
  String get chatEmailResendFailedDetails => '无法重新发送邮件。';

  @override
  String get authEnableXmppOrSmtp => '请启用 XMPP 或 SMTP 后继续。';

  @override
  String get authUsernamePasswordMismatch => '请输入用户名和密码。';

  @override
  String get authStoredCredentialsOutdated => '已保存的凭据已过期。请手动登录。';

  @override
  String get authMissingDatabaseSecrets =>
      '此账号缺少本地数据库密钥。Axichat 无法打开你现有的聊天。请恢复原安装或重置本地数据后继续。';

  @override
  String get authInvalidCredentials => '用户名或密码错误';

  @override
  String get authGenericError => '发生错误。请稍后重试。';

  @override
  String get authConnectionUnavailable => '无法连接。请检查互联网连接后重试。';

  @override
  String get authStorageLocked => '存储被另一个 Axichat 实例锁定。请关闭其他窗口或进程后重试。';

  @override
  String get authCredentialStorageUnavailable => '安全凭据存储不可用。请重新启动 Axichat 后重试。';

  @override
  String get authLoginCredentialsStorageFailed =>
      '此设备无法存储登录凭据。下次打开应用时，你可能需要重新登录。';

  @override
  String get authEmailServerUnreachable => '无法连接到邮件服务器。请重试。';

  @override
  String get authEmailSetupFailed => '邮件设置失败。请重试。';

  @override
  String get authEmailPasswordMissing => '缺少已保存的邮件密码。请手动登录。';

  @override
  String get authEmailAuthFailed => '邮件身份验证失败。请重新登录。';

  @override
  String get signupContactAdmin => '注册时出现问题。请联系你的服务器管理员。';

  @override
  String get signupFailedTryAgain => '注册失败，请稍后重试。';

  @override
  String get authPasswordMismatch => '两次输入的新密码不一致。';

  @override
  String get authPasswordChangeEmailNotReady => '请先连接电子邮件，再更改密码。';

  @override
  String get authPasswordChangeDisabled => '此账号已禁用密码修改。';

  @override
  String get authPasswordChangeRejected => '当前密码不正确，或新密码不符合服务器要求。';

  @override
  String get authPasswordChangeFailed => '无法修改密码。请稍后重试。';

  @override
  String get authPasswordChangeSuccess => '密码修改成功。';

  @override
  String get authPasswordChangeReconnectPending => '密码已更改。电子邮件正在后台重新连接。';

  @override
  String get authPasswordIncorrect => '密码错误。请重试。';

  @override
  String get authDeviceOnlyPasswordUnavailable => '此设备上的设备托管密码不可用，无法恢复该账号。';

  @override
  String get authAccountNotFound => '未找到账号。';

  @override
  String get authAccountAlreadyExists => '账号已存在。';

  @override
  String get authAccountDeletionDisabled => '此账号已禁用账号删除。';

  @override
  String get authSelfHostedAccountDeletionNotice => '如需删除此自托管账户，请联系你的服务器管理员。';

  @override
  String get authAccountDeletionFailed => '无法删除账号。请稍后重试。';

  @override
  String get authDemoModeFailed => '启动演示模式失败。请重试。';

  @override
  String authLoginBackoff(Object seconds) {
    return '尝试次数过多。请等待 $seconds 秒后重试。';
  }

  @override
  String get signupAvatarCropTitle => '裁剪与聚焦';

  @override
  String get signupAvatarCropHint => '最终头像只会显示圆圈内的区域。';

  @override
  String get xmppOperationPubSubBookmarksStart => '正在同步书签...';

  @override
  String get xmppOperationPubSubBookmarksSuccess => '书签已同步';

  @override
  String get xmppOperationPubSubBookmarksFailure => '书签同步失败';

  @override
  String get xmppOperationPubSubConversationsStart => '正在同步聊天列表...';

  @override
  String get xmppOperationPubSubConversationsSuccess => '聊天列表已同步';

  @override
  String get xmppOperationPubSubConversationsFailure => '聊天列表同步失败';

  @override
  String get xmppOperationPubSubDraftsStart => '正在同步草稿...';

  @override
  String get xmppOperationPubSubDraftsSuccess => '草稿已同步';

  @override
  String get xmppOperationPubSubDraftsFailure => '草稿同步失败';

  @override
  String get xmppOperationDraftSaveStart => '正在保存草稿...';

  @override
  String get xmppOperationDraftSaveSuccess => '草稿已保存';

  @override
  String get xmppOperationDraftSaveFailure => '草稿保存失败';

  @override
  String get xmppOperationPubSubSpamStart => '正在同步垃圾信息列表...';

  @override
  String get xmppOperationPubSubSpamSuccess => '垃圾信息列表已同步';

  @override
  String get xmppOperationPubSubSpamFailure => '垃圾信息列表同步失败';

  @override
  String get xmppOperationPubSubEmailBlocklistStart => '正在同步邮箱屏蔽列表...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess => '邮箱屏蔽列表已同步';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure => '邮箱屏蔽列表同步失败';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart => '正在同步日历...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess => '日历已同步';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure => '日历同步失败';

  @override
  String get xmppOperationPubSubAvatarMetadataStart => '正在同步头像详情...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess => '头像详情已同步';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure => '头像详情同步失败';

  @override
  String get xmppOperationPubSubFetchStart => '正在同步账户更新...';

  @override
  String get xmppOperationPubSubFetchSuccess => '账户更新已同步';

  @override
  String get xmppOperationPubSubFetchFailure => '账户更新同步失败';

  @override
  String get xmppOperationMamLoginStart => '正在同步消息...';

  @override
  String get xmppOperationMamLoginSuccess => '消息已同步';

  @override
  String get xmppOperationMamLoginFailure => '消息同步失败';

  @override
  String get xmppOperationMamGlobalStart => '正在同步完整历史记录...';

  @override
  String get xmppOperationMamGlobalSuccess => '历史记录已同步';

  @override
  String get xmppOperationMamGlobalFailure => '历史记录同步失败';

  @override
  String get xmppOperationMamMucStart => '正在同步群组历史记录...';

  @override
  String get xmppOperationMamMucSuccess => '群组历史记录已同步';

  @override
  String get xmppOperationMamMucFailure => '群组历史记录同步失败';

  @override
  String get xmppOperationMamFetchStart => '正在获取归档消息...';

  @override
  String get xmppOperationMamFetchSuccess => '归档已获取';

  @override
  String get xmppOperationMamFetchFailure => '归档获取失败';

  @override
  String get xmppOperationMucCreateStart => '正在创建群组...';

  @override
  String get xmppOperationMucCreateSuccess => '群组已创建';

  @override
  String get xmppOperationMucCreateFailure => '群组创建失败';

  @override
  String get xmppOperationMucJoinStart => '正在加入群组...';

  @override
  String get xmppOperationMucJoinSuccess => '已加入群组';

  @override
  String get xmppOperationMucJoinFailure => '加入群组失败';

  @override
  String get xmppOperationMucAvatarUpdateStart => '正在更新群组头像...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess => '群组头像已更新';

  @override
  String get xmppOperationMucAvatarUpdateFailure => '群组头像更新失败';

  @override
  String get xmppOperationSelfAvatarPublishStart => '正在发布头像...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => '头像已发布';

  @override
  String get xmppOperationSelfAvatarPublishFailure => '头像发布失败';

  @override
  String get xmppOperationOmemoInitializationStart => '正在准备加密...';

  @override
  String get xmppOperationOmemoInitializationSuccess => '加密已就绪';

  @override
  String get xmppOperationOmemoInitializationFailure => '加密设置失败';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart => '正在更新加密设备...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess => '加密设备已更新';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure => '加密设备更新失败';

  @override
  String get xmppOperationOmemoDeviceRefreshStart => '正在刷新加密设备...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess => '加密设备已刷新';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure => '加密设备刷新失败';

  @override
  String get xmppOperationOmemoSessionStart => '正在准备安全会话...';

  @override
  String get xmppOperationOmemoSessionSuccess => '安全会话已就绪';

  @override
  String get xmppOperationOmemoSessionFailure => '安全会话设置失败';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label（$succeeded/$total）';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart => '正在轮换加密预密钥...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess => '加密预密钥已轮换';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure => '加密预密钥轮换失败';

  @override
  String get chatCapabilityReadReceipts => '已读回执';

  @override
  String get chatCapabilityTypingIndicators => '正在输入指示';

  @override
  String get chatCapabilityMessageHistory => '消息历史记录';

  @override
  String get chatCapabilityGroupChat => '群聊';

  @override
  String get chatSettingsCapabilitiesTitle => '功能';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return '上次检查：$timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => '未报告任何功能';

  @override
  String get commonChange => '更改';

  @override
  String get commonRefresh => '刷新';

  @override
  String get authForgotUsernameOrPassword => '忘记用户名或密码？';

  @override
  String get authAccountRepairRequired => '账号需要修复。请联系支持人员或你的服务器管理员。';

  @override
  String get authIdempotencyConflict => '此请求与上一次尝试不再匹配。请检查表单并重试。';

  @override
  String get authRateLimited => '尝试次数过多。请稍后再试。';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat 仍处于低调运行阶段，因此无法在应用内创建 axi.im 账号。';

  @override
  String get recoveryTitle => '账号恢复';

  @override
  String get recoverySettingsTitle => '账号恢复';

  @override
  String get recoverySettingsDescription => '查看或更改此 axi.im 账号的恢复方式。';

  @override
  String get recoverySettingsPasswordDescription => '输入密码以管理账户恢复方式。';

  @override
  String get recoveryWelcomeTitle => '设置账号恢复';

  @override
  String get recoveryWelcomeDescription => '添加恢复邮箱或身份验证器应用，用于密码重置。';

  @override
  String get recoveryAddEmailAction => '添加恢复邮箱';

  @override
  String get recoveryAddTotpAction => '添加身份验证器应用';

  @override
  String get recoverySkipForNow => '暂时跳过';

  @override
  String get recoveryChooseMethod => '选择恢复方式';

  @override
  String get recoveryEmailCodeAction => '邮箱验证码';

  @override
  String get recoveryAuthenticatorCodeAction => '身份验证器验证码';

  @override
  String get recoveryUsernamePlaceholder => '用户名或 axi.im 地址';

  @override
  String get recoveryAxiAccountRequired => '请输入 axi.im 账号。';

  @override
  String get recoveryEmailPlaceholder => '恢复邮箱';

  @override
  String get recoveryEmailRequired => '请输入恢复邮箱。';

  @override
  String recoveryCodeLabel(int length) {
    return '$length 位验证码';
  }

  @override
  String get recoveryCodeRequired => '请输入验证码。';

  @override
  String get recoveryCodeIncomplete => '请输入 6 位验证码。';

  @override
  String get recoveryNeutralEmailSent => '如果帐户和恢复邮箱匹配，验证码已发送。请检查收件箱和垃圾邮件文件夹。';

  @override
  String get recoveryAuthenticatorCodeHint => '请输入身份验证器应用中的验证码。';

  @override
  String get recoveryNewPasswordHint => '为此账号选择新密码。';

  @override
  String get recoveryPasswordResetComplete => '密码已重置。你可以使用新密码登录。';

  @override
  String get recoveryRestartRequired => '请重新开始账号恢复并重试。';

  @override
  String get recoveryInvalidCode => '验证码无效。';

  @override
  String get recoveryChallengeExpired => '该验证码已过期。请重新开始此步骤。';

  @override
  String get recoveryChallengeFailed => '错误验证码次数过多。请重新开始此步骤。';

  @override
  String get recoveryNotConfigured => '此账号未配置账号恢复。';

  @override
  String get recoveryGenericError => '账号恢复失败。请重试。';

  @override
  String get recoveryEmailTitle => '恢复邮箱';

  @override
  String get recoveryTotpTitle => '身份验证器应用';

  @override
  String get recoveryEnabled => '已启用';

  @override
  String get recoveryNotSet => '未设置';

  @override
  String get recoveryEmailSetupCodeHint => '输入发送到恢复邮箱的验证码。如未收到，请检查垃圾邮件文件夹。';

  @override
  String get recoveryTotpSetupHint => '将此密钥添加到你的身份验证器应用，然后输入 6 位验证码。';

  @override
  String get recoveryTotpSetupStartHint => '为此账号生成身份验证器密钥，然后输入应用中的 6 位验证码。';

  @override
  String get recoveryCreateNewTotpAction => '新建';

  @override
  String get recoveryRemoveEmailTitle => '移除恢复邮箱';

  @override
  String get recoveryRemoveTotpTitle => '移除身份验证器应用';

  @override
  String get recoveryRemoveConfirmMessage => '移除此恢复方式？';

  @override
  String get calendarSyncedReminderNoticeTitle => '提醒通知已关闭';

  @override
  String get calendarSyncedReminderNoticeMessage => '请允许发送通知，以便接收提醒。';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      '请允许使用“闹钟和提醒”，以便在 Axichat 关闭时接收提醒。';

  @override
  String get calendarSyncedReminderEnableAction => '启用';

  @override
  String get calendarReminderLimitedTitle => '提醒受限';

  @override
  String get calendarReminderCapacityMessage =>
      '此设备一次能安排的提醒数量有限。请定期打开 Axichat，以便有空位时安排更多提醒。';

  @override
  String get calendarReminderAppOnlyMessage => '请保持 Axichat 运行，以便在此设备上接收提醒。';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      '部分提醒正在等待空位。请保持 Axichat 运行，以便接收提醒并安排后续提醒。';

  @override
  String get calendarReminderUnavailableMessage =>
      '此设备未能安排部分提醒。请重新打开 Axichat 再试。';

  @override
  String get calendarReminderBeforeStartLabel => '开始前';

  @override
  String get calendarReminderBeforeDeadlineLabel => '截止前';

  @override
  String get calendarReminderAtStartLabel => '开始时';

  @override
  String get calendarReminderAtDeadlineLabel => '截止时';

  @override
  String get calendarReminderAdvancedAlarms => '高级提醒';

  @override
  String get calendarReminderAdvancedAlarmsActive => '已启用';

  @override
  String get calendarReminderAdvancedAlarmsApplied => '已应用高级提醒';

  @override
  String get calendarReminderNotificationsRequiredTitle => '提醒需要通知权限';

  @override
  String get calendarReminderNotificationsRequiredMessage =>
      '打开通知，才能在此设备上添加提醒。';

  @override
  String get calendarReminderOpenSettings => '打开设置';

  @override
  String get calendarReminderMixedLabel => '混合';

  @override
  String get calendarLinkGeoSectionTitle => '链接与位置';

  @override
  String get calendarLinkHint => '链接';

  @override
  String get calendarLatitudeHint => '纬度';

  @override
  String get calendarLongitudeHint => '经度';

  @override
  String get calendarAvailabilityCardShareLabel => '空闲时间';

  @override
  String get calendarAvailabilityCardShareSubtitle => '点按查看空闲/忙碌。';

  @override
  String get calendarAvailabilityViewerSourceLabel => '比较对象';

  @override
  String get calendarAvailabilityViewerPersonalLabel => '个人日历';

  @override
  String get calendarAvailabilityViewerChatLabel => '聊天日历';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return '聊天日历：$label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint => '点按共同空闲时间以请求。';

  @override
  String get calendarAvailabilityViewerTitleFallback => '空闲/忙碌';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return '$owner 的空闲/忙碌';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return '忙碌：$owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => '共同';

  @override
  String commonDurationWeeks(int count) {
    return '$count 周';
  }

  @override
  String commonDurationDays(int count) {
    return '$count 天';
  }

  @override
  String get calendarCategoriesSectionTitle => '类别';

  @override
  String get calendarCategoriesHint => '添加类别';

  @override
  String get calendarAttachmentsTitle => '附件';

  @override
  String get calendarChecklistTitle => '清单';

  @override
  String get calendarParticipantRoleChair => '主持人';

  @override
  String get calendarParticipantRoleRequired => '必需';

  @override
  String get calendarParticipantRoleOptional => '可选';

  @override
  String get calendarParticipantRoleNonParticipant => '非参与者';

  @override
  String get calendarParticipantStatusNeedsAction => '需要操作';

  @override
  String get calendarParticipantStatusAccepted => '已接受';

  @override
  String get calendarParticipantStatusDeclined => '已拒绝';

  @override
  String get calendarParticipantStatusTentative => '暂定';

  @override
  String get calendarParticipantStatusDelegated => '已委派';

  @override
  String get calendarParticipantStatusCompleted => '已完成';

  @override
  String get calendarParticipantStatusInProcess => '进行中';

  @override
  String get calendarInvitationStatusTitle => '邀请状态';

  @override
  String get calendarInvitationMethodLabel => '方法';

  @override
  String get calendarInvitationSequenceLabel => '序列';

  @override
  String get calendarInvitationRequestStatusLabel => '请求状态';

  @override
  String get meetingRequestsTitle => '会议邀请';

  @override
  String get meetingRequestsEmpty => '没有会议邀请';

  @override
  String get meetingsTitle => '会议';

  @override
  String get meetingsEmpty => '暂无会议';

  @override
  String get meetingsNewAction => '新建会议';

  @override
  String get meetingsRequestsTab => '邀请';

  @override
  String get meetingsUpcomingTab => '即将开始';

  @override
  String get meetingsHistoryTab => '历史记录';

  @override
  String get meetingsUpcomingEmpty => '没有即将开始的会议';

  @override
  String get meetingsHistoryEmpty => '没有会议历史记录';

  @override
  String get meetingBasicsLabel => '基本信息';

  @override
  String get meetingGuestsLabel => '来宾';

  @override
  String get meetingAccountRequired => '请选择电子邮件帐户。';

  @override
  String get meetingGuestsRequired => '请至少添加一位参与者。';

  @override
  String get meetingTimeZoneInvalid => '请输入有效时区。';

  @override
  String get meetingDateRangeInvalid => '结束时间必须晚于开始时间。';

  @override
  String get meetingRemovedRecipientsHelp => '发送此更新时，这些参与者将收到取消通知。';

  @override
  String get meetingPeopleLabel => '参与人员';

  @override
  String get meetingGuestRoleRequired => '请在“来宾角色”中为每位来宾选择“必需”或“可选”。';

  @override
  String get meetingGuestRolesLabel => '来宾角色';

  @override
  String get meetingGuestAddressHint => '添加任意电子邮件地址';

  @override
  String get meetingRequestResponsesLabel => '请来宾回复';

  @override
  String get meetingTitleHint => '会议标题';

  @override
  String get meetingUntitledTitle => '未命名会议';

  @override
  String get meetingAccountUnavailable => '此会议的电子邮件账户不可用。';

  @override
  String get meetingAllDayLabel => '全天';

  @override
  String get calendarTimeZoneSetting => '日历时区';

  @override
  String get calendarUseDeviceTimeZone => '使用设备时区';

  @override
  String get calendarTimeZoneInvalidSlot => '所选时区中不存在此时间。';

  @override
  String get meetingTimeZoneLabel => '时区';

  @override
  String get meetingTimeZoneSearchHint => '搜索城市或时区';

  @override
  String get meetingLocationMissing => '未添加地点';

  @override
  String get meetingOpenLink => '打开会议链接';

  @override
  String get meetingLocationFieldLabel => '地点';

  @override
  String get meetingUrlFieldLabel => '会议链接';

  @override
  String get meetingDescriptionFieldLabel => '说明';

  @override
  String get meetingTypeTask => '任务';

  @override
  String get meetingTypeMeeting => '会议';

  @override
  String get meetingConvertAction => '从此项目创建会议';

  @override
  String get meetingScheduleAgain => '再次安排';

  @override
  String get meetingScheduleAgainInvalid => '所选日期的该时间不可用。请选择其他日期。';

  @override
  String get meetingEditAction => '编辑会议';

  @override
  String get meetingRelayWarning => '此电子邮件由其他发件人转发。回复身份来自日历回复内容。';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return '此设备无法执行 $mailbox 的会议操作。';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address 已接受';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address 可能参加';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address 已拒绝';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return '组织者：$address';
  }

  @override
  String meetingLocationLabel(String location) {
    return '地点：$location';
  }

  @override
  String get meetingAcceptAction => '接受';

  @override
  String get meetingRespondAction => '发送回复';

  @override
  String get meetingTentativeAction => '暂定';

  @override
  String get meetingDeclineAction => '拒绝';

  @override
  String get meetingStatusDraft => '草稿';

  @override
  String get meetingStatusScheduled => '已安排';

  @override
  String get meetingStatusPast => '已结束';

  @override
  String get meetingStatusNeedsAction => '需要回复';

  @override
  String get meetingStatusAccepted => '已接受';

  @override
  String get meetingStatusTentative => '暂定';

  @override
  String get meetingStatusDeclined => '已拒绝';

  @override
  String get meetingStatusCancelled => '已取消';

  @override
  String get meetingStatusInvalid => '无效邀请';

  @override
  String meetingResponseSubject(String title) {
    return '回复：$title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return '已接受：$title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return '暂定接受：$title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return '已拒绝：$title';
  }

  @override
  String get meetingSendFailed => '部分会议电子邮件无法发送。请检查收件人并重试。';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return '会议邮件主题不能超过 $max $unit。请缩短会议标题后重试。';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return '会议邀请过大（最多 $max $unit）。请缩短详细内容后重试。';
  }

  @override
  String get meetingInvitationUnsupported => '无法安全处理此邀请。';

  @override
  String get meetingUnavailable => '此会议已不可用。';

  @override
  String get meetingViewOriginalEmail => '查看原始邮件';

  @override
  String get meetingOriginalEmailTitle => '原始邮件';

  @override
  String get meetingViewInChat => '在聊天中查看';

  @override
  String get meetingSourceUnavailable => '原始会议消息不可用。';

  @override
  String get meetingEmailAwaitingSend => '正在等待电子邮件发送确认。';

  @override
  String get meetingInvitationsUseEmail => '邀请通过电子邮件发送。';

  @override
  String get meetingSendInvitationAction => '发送邀请';

  @override
  String meetingRequestSubject(String title) {
    return '邀请：$title';
  }

  @override
  String get meetingRequestComposerSubtitle => '通过电子邮件发送会议请求。';

  @override
  String get meetingEmailActionSubtitle => '将向所选来宾发送取消邮件。';

  @override
  String get meetingEmailMessageLabel => '电子邮件内容';

  @override
  String get meetingRemovedRecipientsLabel => '已移除的参与者';

  @override
  String get meetingRequestSent => '会议电子邮件已提交发送。';

  @override
  String get meetingDetailsTitle => '会议详情';

  @override
  String meetingAttendeesLabel(String addresses) {
    return '参与者：$addresses';
  }

  @override
  String get meetingSendUpdateAction => '发送更新';

  @override
  String get meetingCancelAction => '取消会议';

  @override
  String meetingUpdateSubject(String title) {
    return '已更新：$title';
  }

  @override
  String meetingUpdateBody(String title) {
    return '会议已更新：$title';
  }

  @override
  String get meetingRescheduleTitle => '重新安排会议？';

  @override
  String meetingRescheduleMessage(String title) {
    return '这将更新 $title，并向下方显示的每位来宾发送电子邮件。';
  }

  @override
  String get meetingRescheduleCurrentTime => '当前时间';

  @override
  String get meetingRescheduleNewTime => '新时间';

  @override
  String get meetingRescheduleAction => '重新安排';

  @override
  String meetingCancelSubject(String title) {
    return '已取消：$title';
  }

  @override
  String meetingCancelBody(String title) {
    return '会议已取消：$title';
  }

  @override
  String get meetingScheduleRequired => '请先安排该项目，再发送会议邀请。';

  @override
  String get calendarMethodPublish => '发布';

  @override
  String get calendarMethodRequest => '请求';

  @override
  String get calendarMethodReply => '回复';

  @override
  String get calendarMethodCancel => '取消';

  @override
  String get calendarMethodAdd => '添加';

  @override
  String get calendarMethodRefresh => '刷新';

  @override
  String get calendarMethodCounter => '反提议';

  @override
  String get calendarMethodDeclineCounter => '拒绝反提议';

  @override
  String get calendarIcsDiagnosticsTitle => 'ICS 诊断';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => '元数据';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle => '原始属性';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle => '原始组件';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => '未设置';

  @override
  String get calendarIcsDiagnosticsParametersLabel => '参数';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => '属性';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => '子组件';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => '属性';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => '组件';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => '参数';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    return '$count 个属性';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    return '$count 个子组件';
  }

  @override
  String get calendarRecurrenceFrequencyNever => '从不';

  @override
  String get calendarRecurrenceFrequencyDaily => '每天';

  @override
  String get calendarRecurrenceFrequencyWeekdays => '工作日';

  @override
  String get calendarRecurrenceFrequencyWeekly => '每周';

  @override
  String get calendarRecurrenceFrequencyMonthly => '每月';

  @override
  String get calendarRecurrenceFrequencyYearly => '每年';

  @override
  String get calendarRecurrenceIntervalDays => '天';

  @override
  String get calendarRecurrenceIntervalWeeks => '周';

  @override
  String get calendarRecurrenceIntervalMonths => '个月';

  @override
  String get calendarRecurrenceIntervalYears => '年';

  @override
  String get calendarRecurrenceIntervalTimes => '次';

  @override
  String get calendarRecurrenceRepeatEveryLabel => '每隔';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => '高级规则';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel => '已应用高级规则';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => '已启用';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => '星期规则';

  @override
  String get calendarRecurrenceWeekdayRulesHelper => '添加类似每周一或第 1 个周五的规则。';

  @override
  String get calendarRecurrenceMonthsLabel => '月份';

  @override
  String get calendarRecurrenceMonthDaysLabel => '每月日期';

  @override
  String get calendarRecurrenceMonthDaysHint => '例如 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => '每年日期';

  @override
  String get calendarRecurrenceYearDaysHint => '例如 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => '周数';

  @override
  String get calendarRecurrenceWeekNumbersHint => '例如 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => '位置';

  @override
  String get calendarRecurrenceSetPositionsHint => '例如 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => '额外日期';

  @override
  String get calendarRecurrenceAdditionalDatesHint => '选择要添加的日期';

  @override
  String get calendarRecurrenceExcludedDatesLabel => '排除日期';

  @override
  String get calendarRecurrenceExcludedDatesHint => '选择要排除的日期';

  @override
  String get calendarRecurrenceTimeFiltersLabel => '时间筛选';

  @override
  String get calendarRecurrenceHoursLabel => '小时';

  @override
  String get calendarRecurrenceMinutesLabel => '分钟';

  @override
  String get calendarRecurrenceSecondsLabel => '秒';

  @override
  String get calendarRecurrenceEndHeaderLabel => '结束';

  @override
  String get calendarRecurrenceEndModeNever => '从不';

  @override
  String get calendarRecurrenceEndModeUntil => '指定日期';

  @override
  String get calendarRecurrenceEndModeCount => '重复 N 次后';

  @override
  String get calendarRecurrenceOccurrences => '次';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '约 $count 次';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return '结束于 $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => '每个';

  @override
  String get calendarRecurrenceOrdinalFirst => '第 1 个';

  @override
  String get calendarRecurrenceOrdinalSecond => '第 2 个';

  @override
  String get calendarRecurrenceOrdinalThird => '第 3 个';

  @override
  String get calendarRecurrenceOrdinalFourth => '第 4 个';

  @override
  String get calendarRecurrenceOrdinalFifth => '第 5 个';

  @override
  String get calendarRecurrenceOrdinalLast => '最后一个';

  @override
  String get calendarRecurrenceOrdinalSecondLast => '倒数第 2 个';

  @override
  String get calendarRecurrenceOrdinalThirdLast => '倒数第 3 个';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '倒数第 4 个';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '倒数第 5 个';

  @override
  String get serviceAdvisoryIncidentTitle => 'axi.im 服务事件';

  @override
  String get serviceAdvisoryMaintenanceTitle => 'axi.im 计划维护';

  @override
  String get serviceAdvisoryIncidentLabel => '服务事件';

  @override
  String get serviceAdvisoryMaintenanceLabel => '计划维护';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return '计划于 $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return '持续至 $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return '开始于 $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return '更新于 $time';
  }

  @override
  String get serviceAdvisoryViewStatus => '查看状态';

  @override
  String get serviceAdvisoryDismiss => '关闭状态通知';

  @override
  String get linkedXmppAccountsTitle => '已关联的 XMPP 帐户';

  @override
  String get linkedXmppAccountsDescription => '通过你的其他 XMPP 账户收发私聊消息。';

  @override
  String get linkedXmppAccountsReplyNotice =>
      '选择其他账户会打开该账户与此联系人的独立聊天。当前聊天会保留原有账户和历史记录。';

  @override
  String get linkedXmppAccountsDeviceNotice => '请在每台使用的设备上分别连接每个账户。';

  @override
  String get linkedXmppLoadOlderConversations => '加载更早的对话';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      '包括你以前发送和接收的私聊消息。不会下载附件。';

  @override
  String get linkedXmppOlderConversationsExhausted => '已加载所有可用的关联历史记录。';

  @override
  String get linkedXmppAccountsEmpty => '没有已关联的 XMPP 帐户。';

  @override
  String get linkedXmppAddAccount => '关联 XMPP 帐户';

  @override
  String get linkedXmppEditAccount => '关联帐户设置';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint => '密码（留空以保留当前密码）';

  @override
  String get linkedXmppRememberPasswordLabel => '在此设备上记住该密码';

  @override
  String get linkedXmppRememberPasswordDescription =>
      '如果关闭此选项，退出登录或重启 Axichat 后需要重新输入密码。';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      '你未选择记住主账户，因此此密码仅保留至你退出登录或重启 Axichat。';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat 无法安全地访问、存储或移除已关联的 XMPP 密码。请先检查此设备的安全存储，然后再继续。';

  @override
  String get linkedXmppAdvancedOptions => '高级服务器选项';

  @override
  String get linkedXmppHostPlaceholder => 'XMPP 主机（可选）';

  @override
  String get linkedXmppEndpointSecurityLabel => '连接安全';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => '直接 TLS';

  @override
  String get linkedXmppDiscoveryDescription => '将服务器字段留空以使用帐户域的 DNS 设置。';

  @override
  String get mucRoomBookmarkPending => '聊天室书签等待同步';

  @override
  String get draftSyncProtectedContent => '为保护会话，保留在此设备上';

  @override
  String get contactsSortAlphabetical => '按字母排序';

  @override
  String get contactsSortRecentlyAdded => '最近添加';

  @override
  String get contactsSortRecentlyMessaged => '最近发过消息';

  @override
  String get contactsSaveDestination => '保存到';

  @override
  String get rosterRejectionUnconfirmed => '无法确认拒绝操作，请重试。';

  @override
  String get contactsChooseRoster => '选择联系人列表';

  @override
  String get contactsRoomNotAllowed => '群聊不能添加为联系人。';

  @override
  String contactsRosterNameMismatch(String name) {
    return '服务器保存的姓名是“$name”。继续以保留该姓名并请求查看在线状态。';
  }

  @override
  String get contactsRosterNameMissing => '服务器保存的联系人没有姓名。继续以请求查看在线状态。';

  @override
  String get contactsRosterAddIncomplete => '联系人已保存。请重试以完成在线状态订阅请求。';

  @override
  String contactsAlreadyInRoster(String account) {
    return '已在 $account 的 XMPP 联系人列表中。';
  }

  @override
  String get linkedXmppEnableAccount => '启用';

  @override
  String get linkedXmppDisableAccount => '停用帐户';

  @override
  String get linkedXmppStatusDisabled => '已停用';

  @override
  String get linkedXmppStatusPaused => '已在后台暂停';

  @override
  String get linkedXmppStatusNeedsPassword => '需要密码';

  @override
  String get linkedXmppStatusEncryptionUnavailable => '已连接；OMEMO 不可用';

  @override
  String get linkedAccountCheckInternet => '请检查互联网连接后重试。';

  @override
  String get linkedAccountReconnectPassword => '请输入密码以重新连接。';

  @override
  String get linkedXmppStatusConnectionFailed => '连接失败';

  @override
  String get linkedXmppMamUnsupportedError =>
      '无法导入归档，因为此帐户的服务器不支持 XMPP 消息归档（XEP-0313）。';

  @override
  String get linkedXmppRemoveTitle => '移除关联帐户？';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat 将停止连接 $account。已导入的消息会保留在历史记录中。';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      '该帐户已从 Axichat 中移除，但无法从外部服务器移除其 OMEMO 设备。如果再次关联此帐户，Axichat 将复用该设备，并在下次移除此帐户时再次尝试移除该设备。';

  @override
  String get linkedXmppPrincipalAccountError => '请关联主 Axichat 账户以外的账户。';

  @override
  String get linkedAxiImAccountError => '无法关联 @axi.im 账户。';

  @override
  String get linkedXmppPortError => '请输入 1 至 65535 之间的端口。';

  @override
  String get linkedXmppServerFieldsError => '请同时输入 XMPP 主机和端口，或将两者都留空。';

  @override
  String get chatEncryptionTitle => '消息加密';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => '明文';

  @override
  String get chatPlaintextConfirmation => '此聊天中的新消息将不使用端到端加密发送。';

  @override
  String get chatEncryptionDescription =>
      'OMEMO 会加密消息正文和文件，但新设备可能无法解密较早的归档消息。发送回应或邀请需要兼容的设备。服务器仍可看到输入状态、送达和已读回执，以及路由元数据。';

  @override
  String get chatEncryptionEnableAction => '加密消息';

  @override
  String get chatEncryptionDisableAction => '关闭加密';

  @override
  String get chatEncryptionLearnMore => '了解更多';

  @override
  String get chatEncryptionShowLess => '收起';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      '此消息是为其他设备加密的。在新设备上登录后，较早的消息出现这种情况是正常的。接收过该消息的设备可能仍能显示它。修复或关闭加密都无法解密此消息。';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      '此设备没有读取这条消息所需的密钥。修复无法重新生成该密钥。接收过这条消息的其他设备可能仍保留可读的副本。';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      '此设备没有读取这条消息所需的加密会话。重新安装应用或重置加密后可能出现这种情况。接收过这条消息的其他设备可能仍保留可读的副本。';

  @override
  String get chatEncryptionRepairExplanation =>
      '与发送设备的加密会话无法处理此消息。修复会为后续消息建立新的会话，但不保证能恢复此消息。发送者可能需要重新发送。';

  @override
  String get chatEncryptionRecipientExplanation =>
      '此联系人目前没有可用的兼容加密设备。对方可能需要打开支持旧版 OMEMO 的客户端。请在其设备可用后重试。关闭加密只会影响后续发送，不会重新发送此消息。';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat 无法获取此联系人设备的可用加密密钥。对方的客户端或服务器可能暂时不可用。请在重新连接后，或联系人打开客户端后重试。';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat 无法将此设备的加密密钥发布到你的服务器。联系人需要这些密钥才能向你发送加密消息。请重新连接后重试。';

  @override
  String get chatComposerEncryptedMessageHint => '发送加密消息';

  @override
  String get chatComposerPlaintextMessageHint => '发送明文消息';

  @override
  String chatReceivedThroughLabel(String address) {
    return '通过 $address 接收';
  }

  @override
  String chatSendingFromLabel(String address) {
    return '从 $address 发送';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => '接收自';

  @override
  String get chatMessageDetailsSendingFromLabel => '发送自';

  @override
  String get chatsAllAccounts => '所有帐户';

  @override
  String get chatsFilterAccounts => '按帐户筛选';

  @override
  String chatsAccountLabel(String address) {
    return '帐户：$address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      '请在「设置」中重新连接此邮箱以使用它发送邮件，或改用主账户继续。';

  @override
  String get chatExternalMailboxUnavailable => '此设备上无法使用此邮箱。你可以通过主账户继续。';

  @override
  String get chatLinkedContinueFailed => '无法打开主账户的聊天。你的消息已保留在此处，请重试。';

  @override
  String chatLinkedContinueAs(String address) {
    return '以 $address 继续';
  }

  @override
  String get chatLinkedContinueDescription =>
      '打开主账户与此联系人的独立聊天。当前聊天会保留原有账户和历史记录。';

  @override
  String get chatLinkedRelatedHistory => '关联账号的聊天记录';

  @override
  String get chatLinkedViewHistory => '查看对话';

  @override
  String get chatHistoryImage => '图片';

  @override
  String get chatHistoryVideo => '视频';

  @override
  String get chatHistoryFile => '文件';

  @override
  String chatLinkedUnread(int count) {
    return '$count 条未读的已关联消息';
  }

  @override
  String get omemoFallbackBody => '我向你发送了一条 OMEMO 加密消息，但你的客户端不支持它。';

  @override
  String get commonWorking => '处理中';

  @override
  String get composerPendingRecipientRequired => '请先添加或清除待确认的收件人，再继续。';

  @override
  String get chatsUnreadOnly => '仅未读';

  @override
  String get chatsUnreadFilteredEmpty => '没有符合这些筛选条件的未读会话';

  @override
  String get focusRegionNavigation => '导航';

  @override
  String get focusRegionList => '当前列表';

  @override
  String get focusRegionComposer => '消息编辑器';

  @override
  String get calendarMonthViewAllEvents => '查看所有事件';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date：$eventCount 个事件，$meetingCount 场会议';
  }

  @override
  String get chatHistoryFirstUnread => '首条未读';

  @override
  String get chatHistoryLatest => '最新';

  @override
  String get chatHistoryLoadOlder => '加载更早的消息';

  @override
  String get chatHistoryWrite => '撰写消息';

  @override
  String get chatHistoryEnterMessage => '阅读消息';

  @override
  String get chatHistoryReturnToMessage => '返回消息';

  @override
  String get chatHistoryTargetUnavailable => '此消息已不可用。';

  @override
  String contactsRequestsAction(int count) {
    return 'XMPP 联系人邀请（$count）';
  }

  @override
  String get contactsRequestsTitle => 'XMPP 联系人邀请';

  @override
  String get rosterAcceptRequest => '接受';

  @override
  String get rosterRejectRequest => '拒绝';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return '接受 $jid 的联系人请求';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return '拒绝 $jid 的联系人请求';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return '任务：$title，$date，$timeRange，$status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return '会议：$title，$date，$timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return '全天活动：$title，$date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return '全天会议：$title，$date';
  }

  @override
  String get commonPlay => '播放';

  @override
  String get commonPause => '暂停';

  @override
  String get authShowPassword => '显示密码';

  @override
  String get authHidePassword => '隐藏密码';

  @override
  String get debugDeleteStoredCredentials => '删除已保存的凭据';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return '从$name中移除';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab 和 Shift+Tab 在控件之间移动。F6 和 Shift+F6 在应用区域之间移动。';

  @override
  String get keyboardHelpCollections =>
      '在列表和菜单中使用方向键和 Home/End。Tab 离开列表。Enter 或空格键激活操作。';

  @override
  String get keyboardHelpReading =>
      '在消息历史中，Enter 打开消息内容。Escape 或“返回消息”回到摘要。文本框保留常用的编辑按键。';

  @override
  String get keyboardHelpSurfaces =>
      'Escape 关闭最内层的菜单或对话框，并返回打开它的控件。也可以使用“返回”和“关闭”。';

  @override
  String get keyboardHelpRecipients =>
      '使用 Enter、建议项或“添加”确认收件人。Tab 不会添加收件人。发送前，请确认或清除尚未提交的收件人文本。';

  @override
  String get emailHtmlPreparing => '正在准备消息…';

  @override
  String get emailHtmlPreparationFailed => '无法准备消息。请重试。';

  @override
  String get emailHtmlBudgetExceeded => '此消息过大或过于复杂，无法完整显示。';

  @override
  String get emailHtmlRowHeader => '行标题';

  @override
  String get recoveryCopySecret => '复制身份验证器密钥';

  @override
  String get recoveryCopySetupUri => '复制身份验证器设置链接';

  @override
  String get avatarCropLeftLabel => '左侧位置（像素）';

  @override
  String get avatarCropTopLabel => '顶部位置（像素）';

  @override
  String get avatarCropSideLabel => '正方形大小（像素）';

  @override
  String get avatarCropApply => '应用裁剪';

  @override
  String get avatarCropReset => '居中裁剪';

  @override
  String get avatarCropInvalid => '请输入位于图像边界内的正方形裁剪区域。';

  @override
  String get attachmentPdfLoading => '正在加载文档…';

  @override
  String get attachmentPdfOpenFailed => '无法打开此文档。';

  @override
  String get attachmentPdfPasswordRequired => '请输入文档密码。';

  @override
  String get attachmentPdfPasswordIncorrect => '密码未被接受。请重试。';

  @override
  String get attachmentPdfPasswordLabel => '文档密码';

  @override
  String get attachmentPdfUnlock => '解锁文档';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return '第 $page 页，共 $pageCount 页';
  }

  @override
  String get attachmentPdfPreviousPage => '上一页';

  @override
  String get attachmentPdfNextPage => '下一页';

  @override
  String get attachmentPdfShowText => '阅读页面文本';

  @override
  String get attachmentPdfShowDocument => '显示文档';

  @override
  String get attachmentPdfPageLoading => '正在加载页面文本…';

  @override
  String get attachmentPdfPageFailed => '无法读取此页面的文本。';

  @override
  String get attachmentPdfImageOnly => '此页面没有可提取的文本，可能包含图像或扫描文本。';

  @override
  String get attachmentPdfEmpty => '此文档没有页面。';

  @override
  String get attachmentPdfPageLinks => '页面链接';

  @override
  String attachmentPdfGoToPage(int page) {
    return '转到第 $page 页';
  }

  @override
  String get attachmentPdfTextTruncated => '仅显示此页面的开头部分。';

  @override
  String get attachmentDownloadVideo => '下载视频';

  @override
  String get attachmentPlayVideo => '播放视频';

  @override
  String get attachmentPauseVideo => '暂停视频';

  @override
  String get avatarApplyColor => '应用颜色';

  @override
  String get avatarColorCodeLabel => '颜色代码（AARRGGBB）';

  @override
  String get avatarColorCodeInvalid => '请输入 8 位十六进制数字：透明度、红、绿、蓝。';

  @override
  String get avatarColorPresetAccent => '强调色';

  @override
  String get avatarColorPresetPrimary => '主色';

  @override
  String get avatarColorPresetSecondary => '辅助色';

  @override
  String get avatarColorPresetCard => '卡片';

  @override
  String get avatarColorPresetBackground => '背景';

  @override
  String get avatarColorPresetForeground => '淡化前景色';

  @override
  String get accessibilityMoveUp => '上移';

  @override
  String get accessibilityMoveDown => '下移';

  @override
  String get accessibilityMoveFirst => '移至首位';

  @override
  String get accessibilityMoveLast => '移至末位';

  @override
  String get calendarSidebarWidth => '侧边栏宽度';

  @override
  String get calendarSidebarWidthNarrow => '窄';

  @override
  String get calendarSidebarWidthDefault => '默认';

  @override
  String get calendarSidebarWidthWide => '宽';

  @override
  String get calendarDayEventEditSeries => '编辑系列';

  @override
  String get calendarDayEventSeriesScope => '更改将应用于此系列中的每次重复事件。';

  @override
  String get calendarDayEventSaveSeries => '保存系列';

  @override
  String get calendarDayEventDeleteSeries => '删除系列';

  @override
  String get calendarOccurrenceScopeTitle => '将日程更改应用于';

  @override
  String get calendarOccurrenceScopeInstance => '仅此次';

  @override
  String get calendarOccurrenceScopeFuture => '此次及以后';

  @override
  String get calendarOccurrenceSeriesScope =>
      '完成状态仅适用于此次。标题、描述、地点、优先级、清单、截止日期、提醒、重复规则及其他详细信息适用于整个系列。';

  @override
  String get calendarTaskUnavailable => '此任务已不可用。请关闭编辑器，然后重新选择任务。';

  @override
  String get calendarPasteTask => '粘贴任务…';

  @override
  String get attachmentZoomIn => '放大';

  @override
  String get attachmentZoomOut => '缩小';

  @override
  String get attachmentFitImage => '适应窗口';

  @override
  String get attachmentEnterFullscreen => '进入全屏';

  @override
  String get attachmentExitFullscreen => '退出全屏';

  @override
  String get attachmentAlreadyZoomedIn => '已放大到最大';

  @override
  String get attachmentAlreadyZoomedOut => '已缩小到最小';

  @override
  String get attachmentImageNavigationHint => '使用方向键平移。';

  @override
  String get backgroundMessagingWaitingForNetwork => '等待网络连接';

  @override
  String get backgroundMessagingPartiallyConnected => '部分消息账户已断开连接';

  @override
  String get backgroundMessagingActionRequired => '打开 Axichat 以恢复消息收发';

  @override
  String get backgroundMessagingReconnecting => '正在重新连接…';

  @override
  String chatsThruAccount(String address) {
    return '通过：$address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return '关联账户：$address';
  }

  @override
  String get calendarQuickAddTitle => '快速添加';

  @override
  String get calendarQuickAddMeeting => '快速添加会议';

  @override
  String get profileConnectChatAccounts => '连接现有聊天账户';

  @override
  String get profileConnectEmailAccounts => '连接现有电子邮件账户';

  @override
  String get calendarLinkFormatHint => '包含链接协议，例如 https://example.com。';

  @override
  String get calendarLatitudeFormatHint => '十进制度数，−90 到 90。';

  @override
  String get calendarLongitudeFormatHint => '十进制度数，−180 到 180。';

  @override
  String get calendarCoordinatesInvalid => '请输入两项坐标，数值须在所示范围内。';

  @override
  String get meetingTimedLabel => '指定时间';

  @override
  String get meetingWhenLabel => '时间';

  @override
  String get meetingWhereLabel => '地点与加入方式';

  @override
  String get meetingLocalAccountLabel => '你的账户';

  @override
  String get meetingAttendeesTitle => '参加者';

  @override
  String get meetingYourResponseTitle => '回复邀请';

  @override
  String get meetingManageTitle => '管理会议';

  @override
  String get meetingInvitationStatusLabel => '邀请状态';

  @override
  String get meetingDisplayedTimeZoneLabel => '显示时间的时区';

  @override
  String get meetingInvitationTimeZoneLabel => '邀请时区';

  @override
  String get meetingFloatingTimeLabel => '浮动时间（无时区）';

  @override
  String get meetingPrivateAttendanceHint => '你的出席选择仅对你可见，不会发送邮件。';

  @override
  String get meetingOrganizerNotNotified => '已保存出席选择，尚未通知组织者。';

  @override
  String get meetingAttendanceSaveFailed => '无法保存出席选择，请重试。';

  @override
  String get meetingAttendanceTitle => '你的出席状态';

  @override
  String get meetingOrganizerTitle => '组织者';

  @override
  String get verificationAdvancedTitle => '高级加密';

  @override
  String get verificationCompareDescription =>
      '请当面或通过可信渠道核对指纹，确认一致后再将设备标记为已验证。在此验证某台设备后，该地址的新指纹都需要你在本机批准。';

  @override
  String get verificationRefresh => '刷新设备';

  @override
  String get verificationOwnDevices => '你的设备';

  @override
  String get verificationContactDevices => '联系人的设备';

  @override
  String get verificationInactiveDevices => '非活跃设备';

  @override
  String get verificationInactive => '非活跃';

  @override
  String get verificationNeedsReview => '需要检查';

  @override
  String get verificationAllowed => '已允许，未验证';

  @override
  String get verificationBlocked => '已屏蔽';

  @override
  String get verificationCompromised => '已泄露';

  @override
  String get verificationMarkVerified => '标记为已验证';

  @override
  String get verificationAllowUnverified => '无需验证即可允许';

  @override
  String get verificationBlock => '屏蔽设备';

  @override
  String get verificationRepair => '修复加密';

  @override
  String get verificationKeyUnavailable => '加密密钥不可用。请刷新设备后重试。';

  @override
  String get verificationReviewNotice => '新的加密设备需要检查';

  @override
  String get messageErrorOmemoSessionRepairRequired => '无法解密此消息。';

  @override
  String get verificationRepairDescription =>
      '修复会重新建立此设备的加密会话，但无法恢复从未为此设备加密的消息。';

  @override
  String get verificationRepairRequested => '已请求修复';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider（暂不可用）';
  }

  @override
  String get emailProviderOther => '其他／自定义域名';

  @override
  String get linkedXmppCredentialsRejected => '服务器拒绝登录。请检查账户地址和密码。';

  @override
  String get emailPresetMismatch => '请选择此域的提供商或选择自定义域。';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain 与 $provider 的预设不匹配。请更改地址或选择其他提供商。';
  }

  @override
  String get emailChooseProvider => '选择邮箱服务商';

  @override
  String get emailProviderHelpLink => '服务商设置与故障排除';

  @override
  String get emailProviderGmailHelp =>
      '请启用两步验证并使用应用专用密码。部分受管理账号和高级保护账号无法创建应用专用密码。';

  @override
  String get emailProviderFastmailHelp =>
      '请创建具有邮件访问权限的应用密码。Basic 套餐不支持 IMAP/SMTP。';

  @override
  String get emailProviderAppPasswordHelp =>
      '请在服务商的安全设置中为此应用创建密码，并按要求启用 IMAP。账号限制请参阅服务商说明。';

  @override
  String get emailProviderEnableImapHelp =>
      '请启用 IMAP，并按要求使用应用密码。请参阅服务商指南，确认所在地区的服务器设置。';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP 需要 mail.com Premium，并须在邮箱设置中启用。若账号要求，请使用应用密码。';

  @override
  String get emailProviderZohoHelp =>
      '此预设使用 Zoho 美国个人账户服务器。组织账户或其他地区请使用手动设置，填写 Zoho Mail 中显示的服务器名称。请启用 IMAP 并确认套餐支持。';

  @override
  String get emailProviderTelekomHelp => '请使用 Telekom 的独立邮件程序密码，而非网页登录密码。';

  @override
  String get emailProviderPasswordHelp =>
      '请使用服务商指定的凭据。启用双重验证后可能需要应用密码。使用别名或自定义域名时，请确认登录用户名。';

  @override
  String get emailProviderMicrosoftUnsupported =>
      '暂不支持直接连接 Outlook 和 Microsoft 365。您可将收到的邮件转发至 axi.im 地址。转发不会同步原邮箱。';

  @override
  String get emailProviderOtherHelp =>
      '请使用支持密码验证及 TLS 或 STARTTLS 加密 IMAP/SMTP 的服务商。打开高级设置，输入服务商提供的服务器信息。暂不提供自动发现。';

  @override
  String get emailSetupPreset => '服务商预设';

  @override
  String get emailSetupManual => '手动设置';

  @override
  String get emailServerSettings => '服务器设置';

  @override
  String get emailIncomingServer => '收件服务器（IMAP）';

  @override
  String get emailOutgoingServer => '发件服务器（SMTP）';

  @override
  String get emailServerHost => '服务器主机名';

  @override
  String get emailServerPort => '端口';

  @override
  String get emailServerUsername => '登录用户名';

  @override
  String get emailSameCredentials => '发件使用相同的收件密码';

  @override
  String get emailOutgoingPassword => '发件密码';

  @override
  String get emailAccountConfigured => '已配置';

  @override
  String get emailAccountConnecting => '正在连接';

  @override
  String get emailAccountOffline => '未连接';

  @override
  String get emailAccountError => '连接错误';

  @override
  String get emailSetupMissingOutgoingPassword => '请在高级设置中输入发件密码。';

  @override
  String get emailSetupInvalidSettings => '请打开高级设置，检查两组服务器名称、端口、安全模式和登录用户名。';

  @override
  String get emailSetupNetworkError => '无法连接邮件服务器。请检查网络和服务器设置后重试。';

  @override
  String get emailSetupTimeout => '连接超时。请检查互联网连接和服务器设置后重试。';

  @override
  String get emailSetupCertificateError => '无法验证服务器的安全连接。请向服务商确认服务器名称及证书。';

  @override
  String get emailSetupStorageError => '无法保存账号设置。请检查可用存储空间后重试。';

  @override
  String get emailInitializationError => '无法打开此设备上的邮件存储。请重启 Axichat 后重试。';

  @override
  String get emailSetupBusy => '另一项账号操作仍在进行，请等待完成。';

  @override
  String get emailSetupRecoveryRequired =>
      '账号操作仍在进行，结果尚未确定。请等待完成后再更改设置。如果问题持续，请重启 Axichat 并检查账号设置。';

  @override
  String get emailAdvancedSettings => '高级设置';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return '无法为 $address 连接 $provider。';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return '$address 连接 $provider 时出现问题。';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return '请在邮件账号设置中为 $address 重新登录 $provider。';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider（$address）：$message';
  }

  @override
  String get shareIntentTextTooLong => '分享的文本过长。请选择较少的文本后重新分享。';

  @override
  String get shareIntentInvalidText => '分享的文本包含不支持的字符。请从原应用重新分享。';

  @override
  String shareIntentTooManyAttachments(int count) {
    return '每次最多可分享 $count 个附件。请选择较少的文件后重试。';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      '无法读取一个或多个分享的附件。请从原应用重新分享这些文件。';

  @override
  String get shareIntentPreparationFailed => '无法打开分享的内容。请尝试从原应用重新分享。';

  @override
  String get designPreviewTitle => '设计预览';

  @override
  String get designPreviewDescription => '在此设备上比较优化后的界面与当前设计。';

  @override
  String get designPreviewRefined => '优化界面';

  @override
  String get chatAddSubject => '添加主题';

  @override
  String get chatHideSubject => '隐藏主题';

  @override
  String get recoverySendCodeAction => '发送恢复验证码';

  @override
  String get recoveryVerifyCodeAction => '验证验证码';

  @override
  String get recoveryResetPasswordAction => '重置密码';

  @override
  String get attachmentVideoBack => '后退 10 秒';

  @override
  String get attachmentVideoForward => '前进 10 秒';

  @override
  String draftAttachmentCount(int count) {
    return '$count 个附件';
  }

  @override
  String get toastExpand => '展开通知';

  @override
  String get toastCollapse => '收起通知';

  @override
  String toastStackPosition(int position, int count) {
    return '第 $position 条，共 $count 条';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return '某个账号列出的加密设备超过了 $limit 台，因此已停止加密。账号所有者需要先移除不再使用的设备，然后再重试。';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut => '加密设置超时。请重试。';

  @override
  String get notificationsPermissionDescription => '允许在此设备上显示消息通知。';

  @override
  String get notificationsRestartAcknowledgement => '知道了';

  @override
  String get meetingRequestResponsesDescription => '无论是否勾选，都会发送邀请。';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      '以下是附件下载的默认偏好设置。每个聊天可以使用不同设置。';

  @override
  String get attachmentCalendarShowSource => '显示日历源文件（.ics）';

  @override
  String get attachmentCalendarHideSource => '隐藏日历源文件';

  @override
  String get accountWebsitePlansAction => '查看方案';

  @override
  String get accountWebsiteBillingAction => '在网站上管理订阅';

  @override
  String get settingsAllowOfflineAccess => '允许离线登录';

  @override
  String get settingsAllowOfflineAccessDescription => '仅在您信任的设备上允许离线登录。';

  @override
  String get settingsOfflineAccessRequiresRememberMe => '需要启用“记住我”。';

  @override
  String get settingsOfflineAccessUnavailable => '此设备无法使用已保存的登录信息。';

  @override
  String get chatsFavoriteAdded => '已添加到收藏';

  @override
  String get chatsFavoriteRemoved => '已从收藏中移除';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return '邀请时间：$time（$zone）';
  }

  @override
  String get unknownSenderTitle => '未知发件人';

  @override
  String get messageRequestsTitle => '未知发件人';

  @override
  String get messageRequestsEmpty => '没有未知发件人';

  @override
  String get messageRequestMoveToRequests => '移至未知发件人';

  @override
  String get messageRequestUpdateFailed => '无法更新此消息请求。';

  @override
  String get settingsUnknownSendersChats => '在收件箱中显示未知发件人';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return '关闭后，请在$destination查看消息。';
  }

  @override
  String messageRequestsWithCount(int count) {
    return '未知发件人（$count）';
  }

  @override
  String get providerSpamNotSpam => '不是垃圾邮件';

  @override
  String get providerSpamPreview => '阅读消息';

  @override
  String get providerSpamHide => '隐藏消息';

  @override
  String get providerSpamMoveQueued => '移动已排队，等待邮箱同步。';

  @override
  String get providerSpamMoveFailed => '邮箱同步期间未能完成移动，仍在排队。';

  @override
  String get providerSpamMoveUnavailable => '此邮件或垃圾邮件文件夹暂不可用。请在设置中重新连接邮箱后重试。';

  @override
  String get providerSpamMoveToSpam => '垃圾邮件';

  @override
  String get spamSourceAxichat => '在 Axichat 中标记为垃圾邮件';

  @override
  String get spamSourceProvider => '位于邮件服务商的垃圾邮件文件夹';

  @override
  String get hostedAccessAllowed => '已启用外部邮箱发送';

  @override
  String get hostedAccessIncluded => '外部发送免费提供';

  @override
  String get hostedAccessRestricted => '此账户无法使用外部邮箱发送';

  @override
  String get hostedAccessUnknown => '发送权限尚未确认';

  @override
  String get hostedAccessSelfHosted => '已启用所有客户端功能';

  @override
  String get hostedAccessRefresh => '刷新权限';

  @override
  String get hostedAccessCredentialsRequired =>
      '请输入 axi.im 账户密码以检查发送权限。无需输入外部邮箱服务商的密码。';

  @override
  String get hostedAccessAuthenticationFailed => '账户密码未被接受。你的聊天会话仍保持登录。';

  @override
  String get hostedAccessInvalidResponse => '账单响应无效，无法检查发送权限。请尝试再次刷新。';

  @override
  String get hostedAccessBillingUnavailable => 'Axichat 服务器目前无法检查发送权限。';

  @override
  String get hostedAccessRateLimited => '权限检查次数过多。请稍后再刷新。';

  @override
  String get hostedAccessTemporaryFailure => '无法检查发送权限。连接到 Axichat 后请重试。';

  @override
  String get hostedAccessSyncPending => '计费服务商尚未完成此账户的更新。我们将稍后重新检查。';

  @override
  String get hostedAccessMailPassword => 'axi.im 邮箱密码';

  @override
  String get hostedAccessXmppPassword => 'axi.im 聊天密码（仅在不同的情况下填写）';

  @override
  String get chatActionReplyAll => '回复全部';

  @override
  String get chatReplyAllUnavailable => '无法读取回复收件人。请在原始邮件可用后重试。';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      '删除 Axichat 账户不会取消单独的 Stripe 订阅。请在网站上单独管理该订阅。即使计费服务不可用，也可以删除账户。';

  @override
  String get unknownSendersViewAll => '查看全部';

  @override
  String get unknownSendersDescription => '在将对话移至收件箱之前先进行审核。';

  @override
  String get searchNoMatches => '未找到结果。';

  @override
  String get chatMarkSenderSpam => '将发件人标记为垃圾邮件';

  @override
  String get unknownSenderPrivacy => '移至收件箱或回复即可接受。你的隐私设置仍然适用。';

  @override
  String get emailReaderContentUnavailable =>
      '此设备上无法获取原始邮件。请重新连接此邮箱，或在邮件服务商处打开邮件。';

  @override
  String get emailReaderDownloadRequired => '下载邮件以阅读内容。';

  @override
  String get searchClear => '清除搜索';

  @override
  String get checkSendingAccess => '检查邮件发送';

  @override
  String get manageSendingAccess => '邮件发送';

  @override
  String get unknownSenderReplyNotice => '回复也会将此对话移至收件箱。';

  @override
  String get spamNotSpamAxichat => '在 Axichat 中取消垃圾邮件标记';

  @override
  String get spamRestoreAxichatDescription => '不再为主账号过滤此发件人。服务商的垃圾邮件文件夹保持不变。';

  @override
  String get spamFilterSenderDescription =>
      '在 Axichat 中为你的主账户过滤此发件人，不会更改服务商文件夹。';

  @override
  String get commonActionInProgress => '请等待当前操作完成。';

  @override
  String get commonActionUnavailable => '此操作暂不可用。';

  @override
  String get chatNavigationFailed => '无法切换对话，请重试。';

  @override
  String get emailAddressedTo => '收件地址';

  @override
  String emailAddressedToValue(String address) {
    return '收件地址：$address';
  }

  @override
  String get emailRecipientSearchPlaceholder => '电子邮件地址或 +标签';

  @override
  String emailRecipientFindExact(String address) {
    return '查找发往 $address 的邮件';
  }

  @override
  String get emailRecipientNoSuggestions => '已下载的邮件中没有匹配地址。请输入完整的电子邮件地址进行搜索。';

  @override
  String get emailRecipientRules => '规则';

  @override
  String get emailRecipientRuleCreate => '创建文件夹规则…';

  @override
  String get emailRecipientRuleEdit => '编辑文件夹规则';

  @override
  String get emailRecipientRuleScope => '符合规则的来信会显示在此文件夹中，并保留在原对话里。';

  @override
  String get emailRecipientRulesEmpty => '暂无文件夹规则。';

  @override
  String emailRecipientRuleDestination(String folder) {
    return '文件夹：$folder';
  }

  @override
  String get emailRecipientRuleDisabled => '已停用';

  @override
  String get emailRecipientMailboxUnavailable => '接收邮箱已不再配置。';

  @override
  String get emailRecipientMailbox => '接收邮箱';

  @override
  String get emailRecipientMailboxChoose => '选择邮箱';

  @override
  String get emailRecipientExactAddress => '完整的收件人电子邮件地址';

  @override
  String get emailRecipientFolderChoose => '选择文件夹';

  @override
  String get emailRecipientRuleEnabled => '已启用';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return '在 $folder 中显示与 $address 匹配的邮件。';
  }

  @override
  String get emailRecipientRuleSaveFailed => '无法保存规则。请检查地址、接收邮箱和文件夹后重试。';

  @override
  String get emailRecipientFolderUnavailable => '文件夹不可用';

  @override
  String get emailRecipientFindMessages => '查找邮件';

  @override
  String get emailRecipientTo => '收件人';

  @override
  String get emailFolderRuleHeader => '匹配地址字段';

  @override
  String get emailRecipientRuleAddress => '收件人或抄送';

  @override
  String get emailRecipientCc => '抄送';

  @override
  String get folderLoadMore => '加载更多';

  @override
  String get folderLoadMessagesFailed => '无法加载消息，请重试。';

  @override
  String get chatPinRetention => '置顶消息保留 31 天';

  @override
  String get draftHistoryLoading => '正在加载较早的草稿…';

  @override
  String get draftHistoryLoadMore => '加载更多草稿';

  @override
  String get draftHistoryRetry => '重试加载较早的草稿';

  @override
  String get draftSentStatusNotSynced => '无法同步发送状态';

  @override
  String get folderLoadingMore => '正在加载更多消息…';

  @override
  String get folderSearchOlder => '搜索更早的消息';

  @override
  String get chatMessageNoTextPreview => '无文本预览';

  @override
  String get historyEmailTitle => '邮件历史';

  @override
  String get historyOlderAvailable => '还有更多历史记录';

  @override
  String get historyOlderExhausted => '没有更早的邮件';

  @override
  String get historyOlderUnknown => '剩余历史记录未知';

  @override
  String get historyCheckingEmail => '正在检查邮件历史';

  @override
  String get historyImportingEmail => '正在导入邮件';

  @override
  String get emailSentAs => '发件显示名称';

  @override
  String get emailRecipientRuleNoMailbox => '请连接邮件账号以创建规则。';

  @override
  String get emailRecipientRuleConditions => '填写一个或两个字段。每个已填写的字段都必须至少匹配一个地址。';

  @override
  String get emailRecipientRuleRequired => '必填';

  @override
  String get emailRecipientRuleAddressHint => '电子邮件地址或标签';

  @override
  String get emailRecipientRuleExampleTag => 'shopping';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+shopping@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return '输入 $tag 或 +$tag 即可匹配 $example。';
  }
}

/// The translations for Chinese, as used in Hong Kong (`zh_HK`).
class AppLocalizationsZhHk extends AppLocalizationsZh {
  AppLocalizationsZhHk() : super('zh_HK');

  @override
  String get emailSenderImagePreferenceSaveFailed => '無法儲存此寄件者的圖片顯示偏好。';

  @override
  String get syncedSettingOffline => '請重新連接此帳戶以更改此設定。';

  @override
  String get syncedContactOffline => '請重新連接此帳戶以更改聯絡人。';

  @override
  String get emailExternalImagesHidden => '外部圖片已隱藏';

  @override
  String get emailShowImagesOnce => '僅顯示一次';

  @override
  String get emailAlwaysShowSenderImages => '一律顯示此寄件者的圖片';

  @override
  String get attachmentUseDefaults => '使用預設設定';

  @override
  String get attachmentDocumentsLabel => '文件';

  @override
  String get attachmentArchivesLabel => '壓縮檔';

  @override
  String attachmentDefaultTypes(String types) {
    return '預設檔案類型：$types';
  }

  @override
  String get attachmentNoAutoDownloads => '不自動下載';

  @override
  String get attachmentRequestRestriction => '將此對話移至收件箱即可下載附件。';

  @override
  String get attachmentSpamRestriction => '垃圾郵件中的附件無法使用。';

  @override
  String get attachmentBlockRestriction => '解除封鎖此對話以下載附件。';

  @override
  String get attachmentImagesInChatsHint => '自動下載收件箱中的圖片，包括新寄件者傳送的圖片。';

  @override
  String get recipientProtocolConflict => '請先移除此收件人，再選擇其他傳送方式。';

  @override
  String get recipientsPreferEmail => '優先使用電郵';

  @override
  String get recipientsPreferXmpp => '優先使用 XMPP';

  @override
  String get recipientProtocolFixed => '此對話已使用其他傳送方式。';

  @override
  String blocklistAddressUnsupported(String address, String protocol) {
    return '無法透過 $protocol 封鎖 $address。';
  }

  @override
  String get blocklistBlockOn => '封鎖帳戶';

  @override
  String get blocklistOwnXmppAddress => '無法在此帳戶中封鎖自己的 XMPP 地址。';

  @override
  String get blocklistAllMyAccounts => '我的所有帳戶';

  @override
  String get blocklistAddresses => '地址';

  @override
  String get historySentLabel => '已傳送';

  @override
  String historyChecked(int n) {
    return '已檢查 $n 項';
  }

  @override
  String historyCheckedOfTotal(int n, int total) {
    return '已檢查 $n/$total 項';
  }

  @override
  String get historyProviderSentFolder => '供應商標記的已傳送資料夾';

  @override
  String get historyFolderListHelp => '這裡列出哪些資料夾？';

  @override
  String get historyCountHelp => '為甚麼數量不同？';

  @override
  String get historySkippedHelp =>
      '這些電郵未加入對話。這可能是因為內容無法讀取、地址無法配對至對話，或寄件地址需要確認。';

  @override
  String historyStoredCount(int n) {
    return '此裝置上有 $n 則訊息';
  }

  @override
  String historyCurrentSentFolder(String folder) {
    return '目前的已傳送資料夾：$folder';
  }

  @override
  String get historyUseFolder => '使用此資料夾';

  @override
  String get historyFolderOptions =>
      '收件箱會單獨匯入。清單顯示可讀取的其他資料夾，但不包括標記為垃圾桶、垃圾郵件、草稿、所有郵件或已加星號的資料夾。其他資料夾仍保留在伺服器上。';

  @override
  String get historyXmppCheckedHelp => '封存中亦可能包含回條、對話更新和此裝置上已有的訊息。';

  @override
  String get historyEmailCheckedHelp => '此裝置上已有的訊息不會重複匯入。';

  @override
  String historyImportedTotal(int n) {
    return '已匯入 $n';
  }

  @override
  String get historySyncFailed => '記錄同步失敗';

  @override
  String get historyRetry => '重試匯入記錄';

  @override
  String get historyInboxLabel => '收件匣';

  @override
  String get historyNoSentFolder => '寄件備份資料夾無法使用';

  @override
  String get historyReviewAliases => '檢查別名';

  @override
  String get historySelectSentFolder => '選擇寄件備份資料夾';

  @override
  String get historySentUnavailable => '沒有可供匯入的寄件備份資料夾。';

  @override
  String historyConfirmAlias(String address) {
    return '在此郵箱的歷史記錄中使用 $address 作為別名';
  }

  @override
  String xmppDomainBlockManagement(String domain) {
    return '網域 $domain 已被封鎖。請在「設定 → 封鎖清單」中管理此規則。';
  }

  @override
  String get blocklistManage => '管理封鎖';

  @override
  String emailBlockRuleRemoved(String address, String scope) {
    return '已移除對 $address 的封鎖（$scope）。';
  }

  @override
  String emailBlockRuleRemovedStillBlocked(
    String address,
    String scope,
    String remaining,
  ) {
    return '已移除對 $address 的封鎖（$scope）。以下帳戶仍封鎖此寄件者：$remaining。';
  }

  @override
  String get emailInternetMessageIdLabel => 'Message-ID';

  @override
  String get emailMailingListLabel => '郵件清單';

  @override
  String get homeTabNew => '新訊息';

  @override
  String emailBlockMailboxDescription(String mailbox) {
    return '適用於 $mailbox。';
  }

  @override
  String get emailGlobalBlockManagement => '所有郵箱都已封鎖此寄件者。請在「設定 → 封鎖清單」中管理此規則。';

  @override
  String get blocklistChooseTarget => '選擇要在哪個帳戶封鎖';

  @override
  String get blocklistSaveFailed => '伺服器已套用更改，但無法在此裝置上儲存封鎖清單。';

  @override
  String get emailBlockAllAccountsDescription => '適用於 Axichat 中所有電郵帳戶的此寄件者。';

  @override
  String get emailBlockRuleChanged => '已儲存的封鎖設定已變更。';

  @override
  String get emailBlockProjectionPending => '已在 Axichat 中儲存。郵箱變更正在等候同步。';

  @override
  String get spamSourceProviderShort => '服務商垃圾郵件';

  @override
  String get spamSourceAxichatShort => 'Axichat 垃圾郵件規則';

  @override
  String draftSendingAccountsCount(int count) {
    return '$count 個寄件帳號';
  }

  @override
  String get draftSendingAccountUnselected => '未選取寄件帳號';

  @override
  String get senderNotSaved => '不在你的聯絡人中';

  @override
  String get senderSaved => '已儲存至聯絡人';

  @override
  String get senderInChats => '在收件箱中';

  @override
  String get senderActionUnavailable => '此帳戶無法使用此操作。';

  @override
  String get senderContactRequired => '請先移除此聯絡人，再將對話移至未知寄件者。';

  @override
  String get senderContactUpdateFailed => '無法更新此聯絡人。';

  @override
  String get providerSpamMovedToInbox => '已移至郵箱的收件匣。';

  @override
  String get providerSpamMovedToSpam => '已移至郵箱的垃圾郵件資料夾。';

  @override
  String get spamProviderStillFiltered => '此對話仍被 Axichat 篩選。';

  @override
  String messageRequestsSummary(int conversations, int unread) {
    return '$conversations 個對話 · $unread 則未讀訊息';
  }

  @override
  String get chatAxichatInviteAddCompact => '加入 Axichat 邀請';

  @override
  String get conversationAccountXmppOnly => '只限 XMPP';

  @override
  String get recipientTransportsMixed => '混合';

  @override
  String get recipientModeConflict => '請先移動或移除另一欄中的收件人。';

  @override
  String recipientMoveToTransport(String transport) {
    return '移至 $transport';
  }

  @override
  String get noSendingAccountForRecipients => '沒有帳戶可以聯絡所有收件人。';

  @override
  String get conversationAccountEmailOnly => '只限電郵';

  @override
  String get conversationAccountMixedTransports => '不支援混合收件人';

  @override
  String get conversationAccountDisabled => '已在設定中停用';

  @override
  String get conversationAccountSignInRequired => '請重新登入';

  @override
  String get conversationAccountAccessUnknown => '無法確認郵件傳送權限';

  @override
  String get conversationAccountPlanRestricted => '外部傳送權限無法使用';

  @override
  String get conversationAccountCurrent => '目前';

  @override
  String chatsRemoveConfirmMessage(Object chatTitle) {
    return '從聊天清單中移除 $chatTitle？除非你同時選擇刪除訊息，否則訊息將保留。';
  }

  @override
  String chatSelectionRemoveConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '從聊天清單中移除 # 個聊天？除非你同時選擇刪除訊息，否則訊息將保留。',
    );
    return '$_temp0';
  }

  @override
  String get settingsCurrentPlan => '傳送權限';

  @override
  String get settingsPlanFree => 'Free';

  @override
  String get settingsPlanPro => 'Pro';

  @override
  String get settingsPlanUnavailable => '暫不可用';

  @override
  String get settingsSubscriptionManagement => '請前往 axi.chat 管理訂閱。';

  @override
  String get chatSettingsChattingWith => '聊天對象';

  @override
  String get chatSettingsSendingFrom => '傳送帳戶';

  @override
  String get linkedAccountsPushNotice => '已連接帳戶的通知取決於此裝置檢查新訊息。';

  @override
  String get meetingConferenceLabel => '線上參與';

  @override
  String get meetingConferenceLinkLabel => '視訊或通話連結';

  @override
  String get meetingJoinConference => '加入會議';

  @override
  String get meetingDialInLabel => '電話接入';

  @override
  String get meetingEventPageLabel => '活動頁面';

  @override
  String get meetingConferenceInvalid => '請輸入完整且有效的通話連結。';

  @override
  String chatsDeleteLocalConfirmMessage(Object chatTitle) {
    return '僅從此裝置刪除 $chatTitle 及其訊息？';
  }

  @override
  String chatSelectionDeleteLocalConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '僅從此裝置刪除 # 個聊天及其訊息？',
    );
    return '$_temp0';
  }

  @override
  String get calendarCompletedTasksHidden => '已隱藏已完成的任務。';

  @override
  String get calendarCompletedTasksShown => '已顯示已完成的任務。';

  @override
  String get calendarNothingToUndo => '沒有可復原的變更。';

  @override
  String get calendarNothingToRedo => '沒有可重做的變更。';

  @override
  String get calendarAlreadyOnToday => '日曆已顯示今天。';

  @override
  String get chatDeleteForMe => '從此裝置刪除';

  @override
  String get chatDeleteForMeConfirm => '從此裝置刪除此訊息？其他裝置上仍會保留。';

  @override
  String get chatDeleteEmail => '刪除電郵';

  @override
  String get chatMailboxDeletionUnavailable => '無法識別此電郵在郵箱中的副本。';

  @override
  String get chatDeleteEmailConfirm => '從此裝置及郵箱刪除此電郵？其他裝置上已下載的副本可能仍會保留。';

  @override
  String get chatDeletionSuccess => '訊息已刪除。';

  @override
  String get chatDeletionFailed => '無法刪除訊息，請重試。';

  @override
  String get notificationChannelTransfers => '傳輸';

  @override
  String get calendarPriorityLabel => '優先級';

  @override
  String get keyboardShortcutNextControl => '下一個控制項';

  @override
  String get keyboardShortcutPreviousControl => '上一個控制項';

  @override
  String get keyboardShortcutNextRegion => '下一個區域';

  @override
  String get keyboardShortcutPreviousRegion => '上一個區域';

  @override
  String get keyboardShortcutMoveWithinList => '在清單和選單中導覽';

  @override
  String get keyboardShortcutCloseSurface => '關閉選單或對話框';

  @override
  String get keyboardShortcutAddRecipient => '新增收件者';

  @override
  String get chatAxichatInviteAction => '邀請使用 Axichat';

  @override
  String get chatAxichatInvitePrompt => '邀請使用 Axichat';

  @override
  String get chatAxichatInviteAdd => '加入邀請文字';

  @override
  String get chatAxichatInviteDismiss => '關閉邀請提示';

  @override
  String chatAxichatInviteBody(String url) {
    return '在 Axichat 上聯絡我：$url';
  }

  @override
  String get chatAxichatInvitePreferenceFailed => '無法更新你的邀請偏好設定。請重試。';

  @override
  String get calendarReminderInactiveStart => '設定開始時間後才會生效。';

  @override
  String get calendarReminderInactiveDeadline => '設定截止時間後才會生效。';

  @override
  String get calendarReminderSelectionInactive => '未設定相應開始時間或截止時間的任務，其提醒暫不生效。';

  @override
  String get meetingLocalRemindersTitle => '你的提醒';

  @override
  String get meetingReminderSaveFailed => '無法儲存提醒設定。請重試。';

  @override
  String get meetingEndedReadOnly => '會議已結束，無法再更改。';

  @override
  String get meetingReminderNotSaved => '會議結束前未能儲存你對提醒的變更。';

  @override
  String get meetingReviewOutdated => '會議在你確認期間發生了變更。傳送前請重新確認。';

  @override
  String get meetingPreviousSendCompleted => '上次電郵已提交傳送';

  @override
  String get meetingPreviousSendFailed => '上次傳送：失敗';

  @override
  String get meetingPreviousSendNotAttempted => '上次傳送：未嘗試';

  @override
  String get meetingFloatingTimeZoneHint => '留空表示浮動時間（無時區）。';

  @override
  String get appTitle => 'Axichat';

  @override
  String get desktopMenuFile => '檔案';

  @override
  String get desktopMenuEdit => '編輯';

  @override
  String get desktopMenuView => '顯示';

  @override
  String get desktopMenuWindow => '視窗';

  @override
  String get desktopMenuSettings => '設定…';

  @override
  String get commonUndo => '復原';

  @override
  String get commonRedo => '重做';

  @override
  String get homeTabChats => '聊天';

  @override
  String get homeTabContacts => '聯絡人';

  @override
  String get homeBottomNavHome => '主頁';

  @override
  String get homeTabDrafts => '草稿';

  @override
  String get homeTabFolders => '資料夾';

  @override
  String get homeTabImportant => '重要';

  @override
  String get homeTabSpam => '垃圾郵件';

  @override
  String get homeTabBlocked => '已封鎖';

  @override
  String get homeFoldersCustomComingSoon => '自訂資料夾即將推出';

  @override
  String get folderPickerTitle => '加入資料夾';

  @override
  String get folderPickerEmpty => '建立資料夾以儲存此訊息。';

  @override
  String get folderPickerAddFailed => '無法將此訊息加入資料夾。';

  @override
  String get folderPickerUpdateFailed => '無法更新此資料夾。';

  @override
  String get folderPickerRuleDerived => '由聯絡人規則套用';

  @override
  String get folderSystemReceipts => '收據';

  @override
  String get folderSystemMarketing => '市場推廣';

  @override
  String get folderSystemNewsletters => '電子報';

  @override
  String get folderCreateTitle => '新增資料夾';

  @override
  String get folderCreateAction => '建立';

  @override
  String get folderCreateAndAddAction => '建立並加入';

  @override
  String get folderCreateFailed => '無法建立此資料夾。';

  @override
  String get folderNameLabel => '資料夾名稱';

  @override
  String get folderNameEmptyError => '輸入資料夾名稱。';

  @override
  String get folderNameReservedError => '此資料夾名稱已保留。';

  @override
  String get folderNameDuplicateError => '已存在同名資料夾。';

  @override
  String get folderNameTooLongError => '資料夾名稱必須不超過 128 位元組。';

  @override
  String get folderMessagesEmpty => '此資料夾尚無訊息';

  @override
  String get folderRemoveMessage => '從資料夾移除';

  @override
  String get folderRemoveMessageFailed => '無法從資料夾移除此訊息。';

  @override
  String get contactFolderRuleAction => '將傳入項目歸檔到...';

  @override
  String get contactFolderRuleMessagesAction => '將傳入訊息歸檔到...';

  @override
  String get contactFolderRuleEmailsAction => '將傳入電郵歸檔到...';

  @override
  String get contactFolderRuleMessagesAndEmailsAction => '將傳入訊息和電郵歸檔到...';

  @override
  String get contactFolderRuleTitle => '將傳入項目歸檔到資料夾';

  @override
  String get contactFolderRuleMessagesTitle => '將傳入訊息歸檔到資料夾';

  @override
  String get contactFolderRuleEmailsTitle => '將傳入電郵歸檔到資料夾';

  @override
  String get contactFolderRuleMessagesAndEmailsTitle => '將傳入訊息和電郵歸檔到資料夾';

  @override
  String get contactFolderRuleClear => '清除規則';

  @override
  String get contactFolderRuleFailed => '無法更新此聯絡人的資料夾規則。';

  @override
  String get homeNoModules => '沒有可用模組';

  @override
  String get homeRailShowMenu => '顯示選單';

  @override
  String get homeRailHideMenu => '隱藏選單';

  @override
  String get homeSplitResizeLeftPane => '調整左側窗格大小';

  @override
  String homeSplitLeftPaneWidth(int percent) {
    return '左側窗格寬度：$percent%';
  }

  @override
  String get homeRailCalendar => '日曆';

  @override
  String get homeSyncTooltip => '立即同步';

  @override
  String get homeSearchPlaceholderTabs => '搜尋分頁';

  @override
  String homeSearchPlaceholderForTab(Object tab) {
    return '搜尋$tab';
  }

  @override
  String get homeSearchOnDeviceMessagesPlaceholder => '搜尋此裝置上的訊息';

  @override
  String homeSearchFilterLabel(Object filter) {
    return '篩選：$filter';
  }

  @override
  String get blocklistFilterAll => '全部已封鎖';

  @override
  String get draftsFilterAll => '所有草稿';

  @override
  String get draftsFilterAttachments => '含附件';

  @override
  String get chatsFilterAll => '所有聊天';

  @override
  String get chatsFilterContacts => '聯絡人';

  @override
  String get chatsFilterNonContacts => '非聯絡人';

  @override
  String get chatsFilterXmppOnly => '只限 XMPP';

  @override
  String get chatsFilterEmailOnly => '只限電郵';

  @override
  String get chatsFilterHidden => '已隱藏';

  @override
  String get spamFilterAll => '所有垃圾郵件';

  @override
  String get spamFilterEmail => '電郵';

  @override
  String get spamFilterXmpp => 'XMPP';

  @override
  String get chatFilterDirectOnly => '只限直接';

  @override
  String get chatFilterAllWithContact => '全部（含聯絡人）';

  @override
  String get chatSearchMessages => '搜尋訊息';

  @override
  String get chatSearchOnDeviceEmailPlaceholder => '搜尋此裝置上的電郵';

  @override
  String get chatSearchSortNewestFirst => '最新優先';

  @override
  String get chatSearchSortOldestFirst => '最早優先';

  @override
  String get chatSearchAnySubject => '任何主題';

  @override
  String get chatSearchExcludeSubject => '排除主題';

  @override
  String get chatSearchImportantOnly => '僅重要';

  @override
  String get chatSearchFailed => '搜尋失敗';

  @override
  String get chatSearchInProgress => '正在搜尋…';

  @override
  String get chatSearchEmptyPrompt => '配對結果會顯示在下方對話中。';

  @override
  String get chatSearchNoMatches => '沒有配對。請調整篩選或再試其他關鍵字。';

  @override
  String chatSearchMatchCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '顯示 $count 個配對結果。',
      one: '顯示 $count 個配對結果。',
    );
    return '$_temp0';
  }

  @override
  String emailSearchOnDeviceHistoryHint(String location) {
    return '從「$location」匯入電郵歷史，以包含較舊電郵。';
  }

  @override
  String filterTooltip(Object label) {
    return '篩選 • $label';
  }

  @override
  String get chatSearchClose => '關閉搜尋';

  @override
  String get chatEmailWebViewTipTitle => '查看完整電郵';

  @override
  String get chatEmailWebViewTipDescription => '點按訊息氣泡以開啟完整電郵檢視。';

  @override
  String get commonSearch => '搜尋';

  @override
  String get commonClear => '清除';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConnect => '連接';

  @override
  String get commonSort => '排序';

  @override
  String get commonFilter => '篩選';

  @override
  String commonLabeledValue(Object label, Object value) {
    return '$label：$value';
  }

  @override
  String get spamEmpty => '暫時沒有垃圾郵件';

  @override
  String get spamMoveToInbox => '不是垃圾郵件';

  @override
  String get spamMoveToastTitle => '已更新';

  @override
  String spamMoveToastMessage(Object chatTitle) {
    return 'Axichat 不再將 $chatTitle 標記為垃圾郵件。';
  }

  @override
  String get chatSpamUpdateFailed => '更新垃圾郵件狀態失敗。';

  @override
  String chatSpamSent(Object chatTitle) {
    return '已將 $chatTitle 標記為垃圾郵件。';
  }

  @override
  String chatSpamRestored(Object chatTitle) {
    return '已移除 $chatTitle 的寄件者篩選規則。';
  }

  @override
  String get chatSpamReportedTitle => '已舉報';

  @override
  String get chatSpamRestoredTitle => '已還原';

  @override
  String get chatMembersLoading => '正在載入成員';

  @override
  String get chatMembersLoadingEllipsis => '正在載入成員…';

  @override
  String get chatAttachmentConfirmTitle => '載入附件？';

  @override
  String chatAttachmentConfirmMessage(Object sender) {
    return '請只載入你信任寄件者的附件。\n\n是否載入來自 $sender 的附件？';
  }

  @override
  String get chatAttachmentConfirmButton => '載入';

  @override
  String get attachmentGalleryRosterTrustLabel => '自動下載來自此用戶的檔案';

  @override
  String get attachmentGalleryRosterTrustHint => '你可以稍後在聊天設定中關閉。';

  @override
  String get attachmentGalleryChatTrustLabel => '一律允許此聊天中的附件';

  @override
  String get attachmentGalleryChatTrustHint => '你可以稍後在聊天設定中關閉。';

  @override
  String get attachmentGalleryRosterErrorTitle => '無法加入聯絡人';

  @override
  String get attachmentGalleryRosterErrorMessage => '已下載此附件一次，但自動下載仍被停用。';

  @override
  String get attachmentGalleryErrorMessage => '無法載入附件。';

  @override
  String get attachmentGallerySortFilterLabel => '排序';

  @override
  String get attachmentGalleryTypeFilterLabel => '類型';

  @override
  String get attachmentGallerySourceFilterLabel => '來源';

  @override
  String attachmentGalleryFilterTriggerLabel(Object filter, Object value) {
    return '$filter：$value';
  }

  @override
  String get attachmentGalleryAllLabel => '全部';

  @override
  String get attachmentGalleryImagesLabel => '圖片';

  @override
  String get attachmentGalleryVideosLabel => '影片';

  @override
  String get attachmentGalleryFilesLabel => '檔案';

  @override
  String get attachmentGallerySentLabel => '已傳送';

  @override
  String get attachmentGalleryReceivedLabel => '已接收';

  @override
  String get attachmentGalleryMetaSeparator => ' - ';

  @override
  String get attachmentGalleryLayoutGridLabel => '網格檢視';

  @override
  String get attachmentGalleryLayoutListLabel => '清單檢視';

  @override
  String get attachmentGallerySortNameAscLabel => '名稱 A-Z';

  @override
  String get attachmentGallerySortNameDescLabel => '名稱 Z-A';

  @override
  String get attachmentGallerySortSizeAscLabel => '大小由小到大';

  @override
  String get attachmentGallerySortSizeDescLabel => '大小由大到小';

  @override
  String get attachmentGalleryOnDeviceSearchPlaceholder => '搜尋此裝置上的附件';

  @override
  String get chatOpenLinkTitle => '開啟外部連結？';

  @override
  String chatOpenLinkMessage(Object url, Object host) {
    return '開啟此地址？\n$url\n\n目標：$host';
  }

  @override
  String chatOpenLinkWarningMessage(Object url, Object host) {
    return '開啟前請仔細檢查此地址：\n$url\n\n目標：$host';
  }

  @override
  String get chatOpenLinkConfirm => '開啟連結';

  @override
  String chatInvalidLink(Object url) {
    return '無效的連結：$url';
  }

  @override
  String chatUnableToOpenHost(Object host) {
    return '無法開啟 $host';
  }

  @override
  String get chatSaveAsDraft => '儲存為草稿';

  @override
  String get chatDraftUnavailable => '暫時無法使用草稿。';

  @override
  String get chatDraftMissingContent => '請先加入訊息、主題或附件再儲存。';

  @override
  String get chatDraftSaved => '已儲存到草稿。';

  @override
  String get chatDraftSaveFailed => '無法儲存草稿，請再試一次。';

  @override
  String get chatInvitePermissionDenied => '你沒有權限邀請用戶加入此聊天室。';

  @override
  String get chatInviteDomainRestricted => '邀請僅限你帳號所在的網域。';

  @override
  String get chatInviteAlreadyMember => '該用戶已是成員。';

  @override
  String get chatInviteSent => '邀請已發送。';

  @override
  String get chatInviteSendFailed => '發送邀請失敗。';

  @override
  String get chatInviteRevoked => '邀請已撤銷';

  @override
  String get chatInviteRevokeFailed => '撤銷邀請失敗。';

  @override
  String get chatInviteJoinSuccess => '已加入聊天室。';

  @override
  String get chatInviteJoinFailed => '無法加入聊天室。';

  @override
  String get chatNicknameUpdated => '暱稱已更新。';

  @override
  String get chatNicknameUpdateFailed => '無法變更暱稱。';

  @override
  String get chatLeaveRoomFailed => '無法離開聊天室。';

  @override
  String get chatDestroyRoomFailed => '無法刪除聊天室。';

  @override
  String get chatRoomAvatarPermissionDenied => '你沒有權限更新聊天室頭像。';

  @override
  String get chatRoomAvatarUpdated => '聊天室頭像已更新。';

  @override
  String get chatRoomAvatarUpdateFailed => '無法更新聊天室頭像。';

  @override
  String get chatPinPermissionDenied => '你沒有權限在此聊天室釘選訊息。';

  @override
  String get chatMessageSentAgain => '訊息已再次傳送。';

  @override
  String get chatMessageForwarded => '訊息已轉發。';

  @override
  String get chatMessageForwardFailed => '無法轉發訊息。';

  @override
  String get chatMessageAddedToFolder => '訊息已加入資料夾。';

  @override
  String get chatMessageAddToFolderFailed => '無法將訊息加入資料夾。';

  @override
  String chatModerationRequested(Object action, Object nickname) {
    return '已為 $nickname 請求執行 $action。';
  }

  @override
  String get chatModerationFailed => '無法完成此操作。請檢查權限或連線。';

  @override
  String get chatAttachmentInaccessible => '所選檔案無法存取。';

  @override
  String get chatAttachmentFailed => '無法加入附件。';

  @override
  String get chatAttachmentView => '檢視';

  @override
  String get chatAttachmentRetry => '重新上傳';

  @override
  String get chatAttachmentRemove => '移除附件';

  @override
  String get commonClose => '關閉';

  @override
  String get toastWhoopsTitle => '哎呀';

  @override
  String get toastHeadsUpTitle => '提醒';

  @override
  String get toastAllSetTitle => '完成';

  @override
  String get chatRoomMembers => '聊天室成員';

  @override
  String get chatCloseSettings => '關閉設定';

  @override
  String get chatSettings => '聊天設定';

  @override
  String get chatEmptySearch => '沒有配對';

  @override
  String get chatEmptyMessages => '沒有訊息';

  @override
  String get chatNoMessagePreview => '沒有訊息預覽';

  @override
  String get chatEmailLoadTimedOutEmptyMessages =>
      '郵件載入時間比平時更長。請檢查網絡連線。如果缺少舊郵件，請前往「設定 → 資料」使用「匯入郵件歷史」。';

  @override
  String get chatComposerEmailHint => '傳送電郵訊息';

  @override
  String get chatComposerEmailWatermark => '由 Axichat 傳送';

  @override
  String get chatComposerDropFiles => '拖放檔案';

  @override
  String get chatTransportChoiceTitle => '選擇傳送方式';

  @override
  String chatTransportChoiceMessage(Object address) {
    return '你想用哪種方式傳送訊息給 $address？';
  }

  @override
  String get chatTransportChoiceAxichatLabel => 'Axichat';

  @override
  String get chatComposerMessageHint => '傳送訊息';

  @override
  String chatComposerFromHint(Object address) {
    return '傳送自 $address';
  }

  @override
  String get chatCrossAccountReplyUnavailableTitle => '開始新訊息？';

  @override
  String get chatCrossAccountReplyUnavailableMessage =>
      '從所選帳戶傳送此回覆時，無法可靠地保留郵件對話串的關聯。你可以移除引文，將其作為新訊息傳送。';

  @override
  String get chatCrossAccountReplyStartNew => '開始新訊息';

  @override
  String get chatComposerEmptyMessage => '訊息不能為空。';

  @override
  String get chatComposerEmailUnavailable => '此聊天無法傳送電郵。';

  @override
  String get chatComposerFileUploadUnavailable => '此伺服器不支援檔案上傳。';

  @override
  String get chatComposerSelectRecipient => '請選擇至少一位收件人。';

  @override
  String get chatComposerEmailRecipientUnavailable => '一位或多位收件人無法使用電郵。';

  @override
  String get chatComposerEmailAttachmentRecipientRequired => '請新增電郵收件人以傳送附件。';

  @override
  String get chatComposerDraftRecipientsUnavailable => '無法解析此草稿的收件人。';

  @override
  String get chatComposerSendFailed => '無法傳送訊息。請再試一次。';

  @override
  String composerSendFailedTo(String names) {
    return '未能傳送給$names。';
  }

  @override
  String composerSendUnconfirmedFor(String names) {
    return '無法確認是否已傳送給$names。';
  }

  @override
  String composerSendNotAttemptedFor(String names) {
    return '尚未嘗試傳送給$names。';
  }

  @override
  String get chatComposerPartialSendWarning => '部分內容可能已經傳送。再次傳送此草稿可能會產生重複內容。';

  @override
  String get chatComposerAttachmentBundleFailed => '無法打包附件，請再試一次。';

  @override
  String get chatEmailOfflineRetryMessage => '電郵離線。同步恢復後再試。';

  @override
  String get chatEmailOfflineDraftsFallback => '電郵離線。訊息將儲存到草稿，直到連線恢復。';

  @override
  String get chatEmailSyncRefreshing => '電郵同步正在更新...';

  @override
  String get chatEmailSyncFailed => '電郵同步失敗。請再試一次。';

  @override
  String get chatReadOnly => '唯讀';

  @override
  String get chatUnarchivePrompt => '取消封存後才可傳送新訊息。';

  @override
  String get chatEmojiPicker => '表情選擇器';

  @override
  String get emojiSkinTone => '膚色';

  @override
  String get emojiSkinToneAsShown => '按顯示效果';

  @override
  String get emojiSkinToneLight => '淺色';

  @override
  String get emojiSkinToneMediumLight => '中淺色';

  @override
  String get emojiSkinToneMedium => '中等';

  @override
  String get emojiSkinToneMediumDark => '中深色';

  @override
  String get emojiSkinToneDark => '深色';

  @override
  String get emojiNoRecents => '暫無最近使用的表情';

  @override
  String get emojiCategoryRecent => '最近使用';

  @override
  String get emojiCategorySmileys => '表情與人物';

  @override
  String get emojiCategoryAnimals => '動物與自然';

  @override
  String get emojiCategoryFoods => '食物與飲品';

  @override
  String get emojiCategoryActivities => '活動';

  @override
  String get emojiCategoryTravel => '旅遊與地點';

  @override
  String get emojiCategoryObjects => '物品';

  @override
  String get emojiCategorySymbols => '符號';

  @override
  String get emojiCategoryFlags => '旗幟';

  @override
  String get emojiBackspace => '退格';

  @override
  String get calendarLocationHistorySuggestion => '來自你的工作';

  @override
  String get calendarLocationSuggestedSuggestion => '建議';

  @override
  String get chatShowingDirectOnly => '僅顯示直接訊息';

  @override
  String get chatShowingAll => '顯示所有訊息';

  @override
  String get chatMuteNotifications => '靜音通知';

  @override
  String get chatEnableNotifications => '啟用通知';

  @override
  String get chatMoveToInbox => '移至收件箱';

  @override
  String get chatReportSpam => '標記為垃圾郵件';

  @override
  String get chatInvite => '邀請';

  @override
  String get chatReactionsNone => '暫無表情回應';

  @override
  String get chatReactionsPrompt => '點一下表情以新增或移除你的回應';

  @override
  String get chatReactionsPick => '選擇一個表情來回應';

  @override
  String get chatMucReferencePending => '正在等待房間確認，之後才能使用回覆、置頂和表情回應。';

  @override
  String get chatMucReferenceUnavailable => '房間確認這則訊息後，才能使用回覆、置頂和表情回應。';

  @override
  String get chatActionReply => '回覆';

  @override
  String get chatActionForward => '轉寄';

  @override
  String get chatActionResend => '重新傳送';

  @override
  String get chatActionSendAgain => '再次傳送...';

  @override
  String get chatActionEdit => '編輯';

  @override
  String get chatActionRevoke => '撤銷';

  @override
  String get chatActionCopy => '複製';

  @override
  String get chatActionCopySubject => '複製主旨';

  @override
  String get chatActionShare => '分享';

  @override
  String get chatActionAddToCalendar => '加入行事曆';

  @override
  String get chatCalendarTaskCopyActionLabel => '複製到行事曆';

  @override
  String get chatCalendarTaskImportConfirmTitle => '加入行事曆？';

  @override
  String get chatCalendarTaskImportConfirmMessage => '此任務來自聊天。加入你的行事曆以便管理或編輯。';

  @override
  String get chatCalendarTaskImportConfirmLabel => '加入行事曆';

  @override
  String get chatCalendarTaskImportCancelLabel => '暫不';

  @override
  String get chatCalendarTaskCopyUnavailableMessage => '行事曆無法使用。';

  @override
  String get chatCalendarTaskCopyAlreadyAddedMessage => '任務已加入。';

  @override
  String get chatCalendarTaskCopySuccessMessage => '任務已複製。';

  @override
  String get chatActionDetails => '詳細資料';

  @override
  String get chatActionSelect => '選取';

  @override
  String get chatActionReact => '回應';

  @override
  String get chatContactRenameAction => '重新命名';

  @override
  String get chatContactEditAction => '編輯聯絡人';

  @override
  String get chatContactRenameTooltip => '重新命名聯絡人';

  @override
  String get chatVerifiedServerAnnouncementTooltip => '已驗證的伺服器公告';

  @override
  String get chatContactRenameTitle => '重新命名聯絡人';

  @override
  String get chatContactRenameDescription => '選擇此聯絡人的顯示名稱。';

  @override
  String get chatContactRenamePlaceholder => '顯示名稱';

  @override
  String get chatContactRenameReset => '重設為預設';

  @override
  String get chatContactRenameSave => '儲存';

  @override
  String get chatContactRenameSuccess => '顯示名稱已更新';

  @override
  String get chatContactRenameFailure => '無法重新命名聯絡人';

  @override
  String get chatComposerSemantics => '訊息輸入框';

  @override
  String get draftSaved => '草稿已儲存';

  @override
  String get draftAutosaved => '已儲存';

  @override
  String get draftAutosaving => '正在自動儲存…';

  @override
  String get draftAutosave => '自動儲存';

  @override
  String get draftErrorTitle => '糟了';

  @override
  String settingsPaletteName(String scheme) {
    String _temp0 = intl.Intl.selectLogic(scheme, {
      'blue': '藍色',
      'gray': '灰色',
      'green': '綠色',
      'neutral': '中性色',
      'orange': '橙色',
      'red': '紅色',
      'rose': '玫瑰色',
      'slate': '石板色',
      'stone': '石色',
      'violet': '紫羅蘭色',
      'yellow': '黃色',
      'zinc': '鋅灰色',
      'other': '$scheme',
    });
    return '$_temp0';
  }

  @override
  String get settingsPlanNameUnavailable => '暫時無法取得計劃名稱';

  @override
  String get draftEmptyTitle => '空白草稿';

  @override
  String settingsOverridesCount(int count) {
    return '$count 個聊天使用自訂設定';
  }

  @override
  String settingsSenderNameDefault(String name) {
    return '預設寄件者名稱：$name';
  }

  @override
  String get chatEncryptionSummary => '使用 OMEMO 加密訊息內容及檔案。';

  @override
  String get emailRecipientRulesIntro => '按寄件人、收件人或副本地址分類收到的電郵。';

  @override
  String get draftNoRecipients => '沒有收件者';

  @override
  String get draftSeparateEmails => '每位收件者都會單獨收到一封電郵。';

  @override
  String get draftSeparateEmailsMixed => '以電郵接收的收件者會各自收到一封電郵。';

  @override
  String get draftSubjectSemantics => '電郵主旨';

  @override
  String get draftSubjectHintOptional => '主旨（可選）';

  @override
  String get draftMessageSemantics => '訊息內容';

  @override
  String get draftMessageHint => '訊息';

  @override
  String get draftSendingStatus => '正在傳送...';

  @override
  String get draftSendingEllipsis => '正在傳送…';

  @override
  String get draftSend => '傳送草稿';

  @override
  String get emailSendConfirmTitle => '傳送前檢查電郵';

  @override
  String get emailSendConfirmMessage => '傳送前請確認以下收件人和內文。';

  @override
  String get emailSendConfirmRecipientsLabel => '收件人';

  @override
  String get emailSendConfirmBodyLabel => '內文';

  @override
  String get emailSendConfirmEmptyBody => '（沒有內文）';

  @override
  String get emailSendConfirmDontShowAgain => '不要再顯示';

  @override
  String get draftDiscard => '捨棄';

  @override
  String get draftGoBack => '返回';

  @override
  String get conversationSendingAccount => '傳送帳戶';

  @override
  String get conversationChooseAccount => '選擇傳送帳戶';

  @override
  String get conversationOpenWith => '使用帳戶開啟';

  @override
  String get conversationAccountUnavailable => '帳戶無法使用';

  @override
  String conversationPrincipalOnly(String account) {
    return '此操作僅可透過 $account 使用。不支援連結帳戶。';
  }

  @override
  String get chatSettingsSafety => '安全';

  @override
  String get draftSave => '儲存草稿';

  @override
  String get recipientOpenGroupChat => '請開啟群組聊天以傳送訊息。';

  @override
  String get draftGroupUnsupported => '群組聊天不支援儲存草稿。';

  @override
  String get draftDuplicate => '複製草稿';

  @override
  String get draftDuplicated => '草稿已複製。';

  @override
  String get draftDuplicateFailed => '無法複製草稿。';

  @override
  String get draftUnsavedChangesTitle => '未儲存的變更';

  @override
  String get draftAttachmentInaccessible => '所選檔案無法存取。';

  @override
  String get draftAttachmentFailed => '無法附加檔案。';

  @override
  String get draftDiscarded => '草稿已捨棄。';

  @override
  String get draftDiscardFailed => '無法捨棄草稿，請再試一次。';

  @override
  String get draftSendFailed => '無法傳送草稿。';

  @override
  String get draftSendInProgress => '此草稿仍在傳送中。請等待目前的傳送完成後再重新開啟或修改。';

  @override
  String get draftConflictTitle => '選擇要保留的草稿';

  @override
  String get draftConflictDescription => '此草稿已在多部裝置上更改。請選擇一個完整版本；各版本不會合併。';

  @override
  String get draftConflictDiscardedVersion => '已捨棄的草稿';

  @override
  String get draftConflictSentVersion => '已傳送的草稿';

  @override
  String get draftConflictKeepVersion => '保留此版本';

  @override
  String get draftConflictChanged => '衝突已發生變化。請查看最新版本。';

  @override
  String get draftConflictUnavailable => '無法取得草稿衝突。請重試。';

  @override
  String get draftConflictSendBlocked => '請重新開啟此草稿，檢查後再傳送。';

  @override
  String get draftSyncPayloadTooLarge => '內容過大，無法同步';

  @override
  String get draftSyncAttachmentUnavailable => '附件無法使用';

  @override
  String get messageXmppContentTooLong => '此訊息太大，無法透過 XMPP 傳送。請縮短訊息或引用內容。';

  @override
  String get messageEmailSubjectTooLong => '電郵主旨過長。請縮短後再傳送。';

  @override
  String get messageReactionLimitReached =>
      '你已達到此訊息的表情回應數量上限。請先移除一個自己的表情回應，再新增。';

  @override
  String get draftSyncFailed => '無法同步';

  @override
  String draftLastModified(String timestamp) {
    return '上次修改：$timestamp';
  }

  @override
  String get draftSyncCloseBeforeRetry => '請關閉此草稿，然後重試同步。';

  @override
  String get draftSyncRetryFailed => '無法重試草稿同步。';

  @override
  String get draftSearchOlder => '搜尋較早的草稿';

  @override
  String get draftLoadOlder => '載入較早的草稿';

  @override
  String get draftHistoryPageChecked => '已檢查較早的草稿';

  @override
  String get draftHistoryCheckAgain => '找不到更多草稿';

  @override
  String get draftHistoryLoadFailed => '無法載入較早的草稿';

  @override
  String get draftRefreshIncomplete => '部分草稿更新尚未載入。';

  @override
  String get draftHistoryReconnect => '重新連線以載入較早的草稿。';

  @override
  String get draftHistoryUnavailable => '此帳戶無法查看草稿記錄。';

  @override
  String get emailSubmissionUnknown => 'Axichat 無法確認此郵件是否已傳送。再次傳送可能會產生重複郵件。';

  @override
  String get emailSubmissionLocalRecordFailed =>
      '郵件已獲接受傳送，但 Axichat 無法在此裝置上儲存其狀態。';

  @override
  String get draftOpen => '開啟草稿';

  @override
  String get draftPartialSendNotice => '部分內容可能已經傳送。再次傳送此草稿可能會產生重複內容。';

  @override
  String get draftSent => '已傳送';

  @override
  String get draftSentClearFailed => '訊息已傳送，但無法清除已儲存的草稿。請先捨棄該草稿再繼續編輯。';

  @override
  String get draftValidationNoContent => '請新增主旨、訊息或附件';

  @override
  String draftFileMissing(Object path) {
    return '檔案在 $path 已不存在。';
  }

  @override
  String get draftAttachmentPreview => '預覽';

  @override
  String get draftRemoveAttachment => '移除附件';

  @override
  String get draftNoAttachments => '尚未有附件';

  @override
  String get draftAttachmentsLabel => '附件';

  @override
  String get draftAddAttachment => '新增附件';

  @override
  String draftTaskDue(Object date) {
    return '到期 $date';
  }

  @override
  String get draftTaskNoSchedule => '未排程';

  @override
  String get draftTaskUntitled => '未命名的任務';

  @override
  String get chatBack => '返回';

  @override
  String get chatErrorLabel => '錯誤！';

  @override
  String get chatSelfTitle => '我';

  @override
  String get chatSenderYou => '你';

  @override
  String get chatInviteAlreadyInRoom => '已在此聊天室。';

  @override
  String get chatInviteWrongAccount => '此邀請不適用於這個帳號。';

  @override
  String get chatShareNoText => '此訊息沒有可分享的文字。';

  @override
  String get chatShareFallbackSubject => 'Axichat 訊息';

  @override
  String chatShareSubjectPrefix(Object chatTitle) {
    return '來自 $chatTitle';
  }

  @override
  String get chatCalendarNoText => '此訊息沒有可加入行事曆的文字。';

  @override
  String get chatCalendarUnavailable => '行事曆目前不可用。';

  @override
  String get chatCopyNoText => '已選訊息沒有可複製的文字。';

  @override
  String get chatCopySuccessMessage => '已複製到剪貼簿';

  @override
  String get chatShareSelectedNoText => '已選訊息沒有可分享的文字。';

  @override
  String get chatForwardInviteForbidden => '無法轉寄邀請。';

  @override
  String get chatForwardedMessageHeader => '轉寄的訊息';

  @override
  String get chatForwardedFromLabel => '寄件者';

  @override
  String get chatForwardedDateLabel => '日期';

  @override
  String get chatForwardedSubjectLabel => '主旨';

  @override
  String get chatAddToCalendarNoText => '已選訊息沒有可加入行事曆的文字。';

  @override
  String get chatComposerAttachmentWarning => '大型附件會分別傳送給每位收件者，可能需要更長時間。';

  @override
  String chatFanOutRecipientLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '收件者',
      one: '收件者',
    );
    return '$_temp0';
  }

  @override
  String chatFanOutFailureWithSubject(
    Object subject,
    int count,
    Object recipientLabel,
  ) {
    return '主題「$subject」傳送給$count$recipientLabel失敗。';
  }

  @override
  String chatFanOutFailure(int count, Object recipientLabel) {
    return '傳送給$count$recipientLabel失敗。';
  }

  @override
  String get chatFanOutRetry => '重試';

  @override
  String get chatSubjectSemantics => '電子郵件主旨';

  @override
  String get chatSubjectHint => '主旨';

  @override
  String get chatCollapseLongEmails => '摺疊長電郵';

  @override
  String get chatExpandLongEmails => '展開長電郵';

  @override
  String get chatAttachmentTooltip => '附件';

  @override
  String get chatImportantMessagesTooltip => '重要訊息';

  @override
  String get chatPinnedMessagesTooltip => '置頂訊息';

  @override
  String get chatPinnedMessagesTitle => '置頂訊息';

  @override
  String get chatAddMessageToFolder => '加入資料夾...';

  @override
  String get chatPinMessage => '置頂訊息';

  @override
  String get chatUnpinMessage => '取消置頂';

  @override
  String get chatPinMessageUnavailable => '此訊息暫時無法置頂。';

  @override
  String get chatMessageAlreadyPinned => '已置頂。';

  @override
  String get chatMessagePinned => '訊息已置頂。';

  @override
  String get chatMessageUnpinned => '訊息已取消置頂。';

  @override
  String get chatPinnedEmptyState => '暫無置頂訊息。';

  @override
  String get chatPinnedLoadFailure => '置頂訊息載入失敗。';

  @override
  String get chatPinnedMissingMessage => '置頂訊息不可用。';

  @override
  String get chatPinnedNoticeBanner => '新的置頂訊息';

  @override
  String get importantMessagesEmpty => '尚無重要訊息';

  @override
  String get chatSendMessageTooltip => '傳送訊息';

  @override
  String get chatBlockAction => '封鎖';

  @override
  String get chatReactionMore => '更多';

  @override
  String get chatQuotedNoContent => '（無內容）';

  @override
  String get chatReplyingTo => '回覆：';

  @override
  String get chatReplyingToComposer => '回覆給...';

  @override
  String get chatForwardPrefix => '轉發：';

  @override
  String get chatCancelReply => '取消回覆';

  @override
  String get chatMessageRetracted => '（已撤回）';

  @override
  String get chatMessageEdited => '（已編輯）';

  @override
  String get chatGuestAttachmentsDisabled => '預覽中已停用附件。';

  @override
  String get chatGuestSubtitle => '訪客預覽 • 本機儲存';

  @override
  String recipientsOverflowMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count 個更多',
      one: '+1 個更多',
    );
    return '$_temp0';
  }

  @override
  String get recipientsCollapse => '收起';

  @override
  String recipientsSemantics(int count, Object state) {
    return '收件者 $count，$state';
  }

  @override
  String get recipientsStateCollapsed => '已收起';

  @override
  String get recipientsStateExpanded => '已展開';

  @override
  String get recipientsHintExpand => '點擊展開';

  @override
  String get recipientsHintCollapse => '點擊收起';

  @override
  String get recipientsHeaderTitle => '傳送至...';

  @override
  String get recipientsFallbackLabel => '收件者';

  @override
  String get recipientsAddHint => '新增...';

  @override
  String recipientsRemoveLabel(String recipient) {
    return '移除 $recipient';
  }

  @override
  String get chatGuestScriptWelcome => '歡迎使用 Axichat：在同一個地方處理聊天、電子郵件與行事曆。';

  @override
  String get chatGuestScriptExternalQuestion => '看起來很清爽。可以傳訊給沒有用 Axichat 的人嗎？';

  @override
  String get chatGuestScriptExternalAnswer =>
      '可以：把聊天格式的郵件發送到 Gmail、Outlook、Tuta 等。如果雙方都用 Axichat，還有群組聊天、表情回應、送達回條等功能。';

  @override
  String get chatGuestScriptOfflineQuestion => '離線或訪客模式可以用嗎？';

  @override
  String get chatGuestScriptOfflineAnswer =>
      '可以：內建離線功能，行事曆在訪客模式下即使沒有帳號或網路也能使用。';

  @override
  String get chatGuestScriptKeepUpQuestion => '它如何幫助我掌握所有事情？';

  @override
  String get chatGuestScriptKeepUpAnswer =>
      '我們的行事曆支援明確排程、艾森豪矩陣、拖放與提醒，讓你專注重要事項。';

  @override
  String get chatGuestScriptBubbleTip => '點按訊息氣泡可開啟轉發、回覆與表情回應等選項。';

  @override
  String get calendarAddTaskTitle => '新增任務';

  @override
  String get calendarTaskNameRequired => '任務名稱 *';

  @override
  String get calendarTaskNameHint => '任務名稱';

  @override
  String get calendarDescriptionHint => '描述（可選）';

  @override
  String get calendarLocationHint => '位置（可選）';

  @override
  String get calendarScheduleLabel => '安排';

  @override
  String get calendarDeadlineLabel => '截止日期';

  @override
  String get calendarInlineReminderDeadlineRequired => '選擇截止日期和時間。';

  @override
  String get calendarRepeatLabel => '重複';

  @override
  String get calendarCancel => '取消';

  @override
  String get calendarAddTaskAction => '新增任務';

  @override
  String get calendarSelectionMode => '選取模式';

  @override
  String get calendarExit => '退出';

  @override
  String calendarTasksSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已選 # 個任務',
      one: '已選 # 個任務',
    );
    return '$_temp0';
  }

  @override
  String get calendarActions => '操作';

  @override
  String get calendarSetPriority => '設定優先級';

  @override
  String get calendarClearSelection => '清除選取';

  @override
  String get calendarExportSelected => '匯出選取';

  @override
  String get calendarDeleteSelected => '刪除選取';

  @override
  String get calendarBatchEdit => '批次編輯';

  @override
  String get calendarBatchTitle => '標題';

  @override
  String get calendarBatchTitleHint => '替已選任務設定標題';

  @override
  String get calendarBatchDescription => '描述';

  @override
  String get calendarBatchDescriptionHint => '設定描述（留空則清除）';

  @override
  String get calendarBatchLocation => '位置';

  @override
  String get calendarBatchLocationHint => '設定位置（留空則清除）';

  @override
  String get calendarApplyChanges => '套用變更';

  @override
  String get calendarAdjustTime => '調整時間';

  @override
  String get calendarSelectionRequired => '套用變更前請先選擇任務。';

  @override
  String get calendarSelectionNone => '請先選擇要匯出的任務。';

  @override
  String get calendarSelectionChangesApplied => '變更已套用至選取的任務。';

  @override
  String get calendarSelectionNoPending => '沒有待套用的變更。';

  @override
  String get calendarSelectionTitleBlank => '標題不能為空。';

  @override
  String get calendarSelectionUnsavedChangesTitle => '待處理的選取變更';

  @override
  String get calendarSelectionUnsavedChangesMessage => '離開選取模式前套用變更？';

  @override
  String get calendarSelectionDiscardChanges => '放棄';

  @override
  String get calendarExportReady => '匯出已儲存。';

  @override
  String calendarExportFailed(Object error) {
    return '匯出所選任務失敗：$error';
  }

  @override
  String get commonBack => '返回';

  @override
  String get commonGoBack => '返回';

  @override
  String get authVerifyPasswordAction => '驗證密碼';

  @override
  String get emailEncryptionEnableAction => '啟用加密';

  @override
  String get emailEncryptionChooseKeyAction => '選擇金鑰設定';

  @override
  String get composeTitle => '撰寫';

  @override
  String get draftComposeMessage => '撰寫訊息';

  @override
  String get draftCompose => '撰寫';

  @override
  String get draftNewMessage => '新訊息';

  @override
  String get draftRestore => '還原';

  @override
  String get draftRestoreAction => '從草稿還原';

  @override
  String get draftForwardConvertAction => '以純文字編輯';

  @override
  String get draftForwardRemoveText => '移除轉寄的文字';

  @override
  String get draftMinimize => '最小化';

  @override
  String get draftUndo => '復原';

  @override
  String get draftRedo => '重做';

  @override
  String get draftExpand => '展開';

  @override
  String get draftExitFullscreen => '退出全螢幕';

  @override
  String get draftCloseComposer => '關閉編輯器';

  @override
  String get draftsEmpty => '尚無草稿';

  @override
  String get draftsEmptyWithAttachments => '沒有附有附件的草稿';

  @override
  String get draftsDeleteConfirm => '刪除草稿？';

  @override
  String get draftNoSubject => '（無主題）';

  @override
  String draftRecipientCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位收件人',
      one: '$count 位收件人',
    );
    return '$_temp0';
  }

  @override
  String get authCreatingAccount => '正在建立您的帳戶…';

  @override
  String get authSecuringLogin => '正在保護您的登入…';

  @override
  String get authLoggingIn => '正在登入…';

  @override
  String get authCancelLogin => '取消登入';

  @override
  String get authToggleSignup => '新用戶？註冊';

  @override
  String get authToggleLogin => '已有帳戶？登入';

  @override
  String get authGuestCalendarCta => '試用行事曆（訪客模式）';

  @override
  String get authLogin => '登入';

  @override
  String get authRememberMeLabel => '在此裝置上記住我';

  @override
  String get authSignUp => '註冊';

  @override
  String get authToggleSelected => '目前選擇';

  @override
  String authToggleSelectHint(Object label) {
    return '點擊以選擇 $label';
  }

  @override
  String get authUsername => '用戶名';

  @override
  String get authUsernameRequired => '請輸入用戶名';

  @override
  String get authUsernameRules =>
      '使用 4–20 個字元。以小寫字母（a–z）開頭，之後可使用小寫字母、數字（0–9）、句點、底線或連字號。';

  @override
  String get authUsernameCaseInsensitive => '請使用小寫字母。';

  @override
  String get authPassword => '密碼';

  @override
  String get authPasswordConfirm => '確認密碼';

  @override
  String get authPasswordRequired => '請輸入密碼';

  @override
  String authPasswordMaxLength(Object max) {
    return '長度必須不超過 $max 個字元';
  }

  @override
  String get authPasswordsMismatch => '兩次密碼不一致';

  @override
  String get authPasswordPending => '正在檢查密碼安全性';

  @override
  String get authPasswordStrength => '密碼強度';

  @override
  String get authPasswordBreached => '此密碼曾出現在資料外洩中。';

  @override
  String get authPasswordSafetyUnavailable => '無法檢查密碼安全性。';

  @override
  String get authPasswordStrengthNone => '無';

  @override
  String get authPasswordStrengthWeak => '弱';

  @override
  String get authPasswordStrengthMedium => '中';

  @override
  String get authPasswordStrengthStronger => '較強';

  @override
  String get authPasswordRiskAcknowledgement => '我了解風險';

  @override
  String get authPasswordRiskError => '請勾選上方的核取方塊以繼續。';

  @override
  String get authPasswordRiskAllowBreach => '即使此密碼出現在外洩中也允許使用。';

  @override
  String get authPasswordRiskAllowWeak => '即使此密碼被視為弱也允許使用。';

  @override
  String get authPasswordRiskAllowUnavailable => '即使無法檢查此密碼是否出現在外洩中也允許使用。';

  @override
  String get authSignupPending => '正在註冊';

  @override
  String get authLoginPending => '正在登入';

  @override
  String get authSignupWelcomeTitle => 'Axichat';

  @override
  String get authSignupWelcomeMessage =>
      '歡迎來到訊息和電郵的下一次進化。\n\nAxichat 仍然鮮為人知，所以目前儲存空間限制較低，訊息也只會在伺服器上保留 31 天。限制之後會逐步提高。請在 https://github.com/axichat/axichat/issues 回報 bug。\n\n點按訊息氣泡即可使用很多功能。試試點一下這則。\n\n為了更可靠地接收訊息，我們建議透過設定畫面啟用背景通知。';

  @override
  String get signupTitle => '註冊';

  @override
  String get signupAccountChoiceTitle => '建立帳戶';

  @override
  String get signupAccountChoiceDescription =>
      '在 axi.chat 建立 axi.im 帳戶，然後返回此處登入。';

  @override
  String get signupCreateOnWebsite => '在 axi.chat 建立帳戶';

  @override
  String get signupUseAnotherServer => '使用其他伺服器';

  @override
  String get signupStepUsername => '選擇用戶名';

  @override
  String get signupStepPassword => '建立密碼';

  @override
  String get signupStepCaptcha => '驗證驗證碼';

  @override
  String get signupStepSetup => '設定';

  @override
  String signupErrorPrefix(Object message) {
    return '錯誤：$message';
  }

  @override
  String get signupChooseServer => '選擇伺服器';

  @override
  String get signupCustomEndpointRequired => '請選擇伺服器以繼續。';

  @override
  String get signupRegisterPrefix => '在 ';

  @override
  String get signupRegisterFormSuffix => ' 建立 axi.im 帳戶，然後在此登入。你亦可選擇自訂伺服器。';

  @override
  String get signupCustomServerDomainRequired => '請輸入自訂伺服器網域。';

  @override
  String get authCustomServerTrailingDot => '請移除伺服器網域名稱末尾的句點。';

  @override
  String get signupCaptchaUnavailable => '驗證碼無法使用';

  @override
  String get signupCaptchaChallenge => '驗證碼挑戰';

  @override
  String get signupCaptchaFailed => '驗證碼載入失敗。請重新整理重試。';

  @override
  String get signupCaptchaLoading => '正在載入驗證碼';

  @override
  String get signupCaptchaInstructions => '請輸入驗證碼圖片中的字元。';

  @override
  String get signupCaptchaReload => '重新載入驗證碼';

  @override
  String get signupCaptchaReloadHint => '看不清時取得新的驗證碼圖片。';

  @override
  String get signupCaptchaPlaceholder => '輸入上方文字';

  @override
  String get signupCaptchaValidation => '輸入圖片中的文字';

  @override
  String get signupContinue => '繼續';

  @override
  String get signupProgressLabel => '註冊進度';

  @override
  String signupProgressValue(
    Object current,
    Object currentLabel,
    Object percent,
    Object total,
  ) {
    return '第 $current/$total 步：$currentLabel。已完成 $percent%。';
  }

  @override
  String get signupProgressSection => '帳戶設定';

  @override
  String get signupPasswordStrength => '密碼強度';

  @override
  String get signupPasswordBreached => '此密碼出現在外洩的資料庫中。';

  @override
  String get signupStrengthNone => '無';

  @override
  String get signupStrengthWeak => '弱';

  @override
  String get signupStrengthMedium => '中';

  @override
  String get signupStrengthStronger => '較強';

  @override
  String get signupRiskAcknowledgement => '我了解風險';

  @override
  String get signupRiskError => '請勾選上方的核取方塊以繼續。';

  @override
  String get signupRiskAllowBreach => '即使此密碼出現在外洩中也允許使用。';

  @override
  String get signupRiskAllowWeak => '即使此密碼被視為弱也允許使用。';

  @override
  String get signupCaptchaErrorMessage => '無法載入驗證碼。\n請點擊重新整理再試一次。';

  @override
  String get signupAvatarRenderError => '無法渲染該頭像。';

  @override
  String get signupAvatarLoadError => '無法載入該頭像。';

  @override
  String get signupAvatarReadError => '無法讀取該圖片。';

  @override
  String get signupAvatarOpenError => '無法開啟該檔案。';

  @override
  String get signupAvatarInvalidImage => '該檔案不是有效的圖片。';

  @override
  String signupAvatarSizeError(Object kilobytes) {
    return '頭像必須小於 $kilobytes KB。';
  }

  @override
  String get signupAvatarProcessError => '無法處理該圖片。';

  @override
  String get signupAvatarEdit => '編輯頭像';

  @override
  String get signupAvatarUploadImage => '上載圖片';

  @override
  String get signupAvatarUpload => '上載';

  @override
  String get signupAvatarShuffle => '隨機預設頭像';

  @override
  String get signupAvatarMenuDescription => '我們會在建立 XMPP 帳戶後發布你的頭像。';

  @override
  String get avatarSaveAvatar => '儲存頭像';

  @override
  String get avatarUseThis => '設定頭像';

  @override
  String get signupAvatarBackgroundColor => '背景顏色';

  @override
  String get signupAvatarDefaultsTitle => '預設頭像';

  @override
  String get signupAvatarCategoryAbstract => '抽象';

  @override
  String get signupAvatarCategoryScience => '科學';

  @override
  String get signupAvatarCategorySports => '運動';

  @override
  String get signupAvatarCategoryMusic => '音樂';

  @override
  String get notificationsRestartTitle => '重新啟動應用程式以啟用通知';

  @override
  String get notificationsRestartSubtitle =>
      '權限已啟用。請關閉並重新開啟 Axichat，以開始在背景接收訊息。';

  @override
  String get notificationsMessageToggle => '背景通知';

  @override
  String get notificationsPermissionEnabled => '此裝置已允許通知。';

  @override
  String get notificationsPermissionDisabled => '此裝置未允許通知。';

  @override
  String get notificationsPermissionEnable => '啟用通知';

  @override
  String get notificationsPermissionSettings => '開啟通知設定';

  @override
  String get notificationsPermissionFailed => '無法更新通知權限。請重試。';

  @override
  String get notificationsRequiresRestart => 'Axichat 在背景執行時繼續接收訊息。';

  @override
  String get notificationsDialogTitle => '啟用訊息通知';

  @override
  String get notificationsDialogIgnore => '暫不';

  @override
  String get notificationsDialogContinue => '啟用通知';

  @override
  String get notificationsDialogDescription =>
      '讓 Axichat 在背景執行時繼續接收訊息。你可以稍後將個別聊天靜音。';

  @override
  String get calendarAdjustStartMinus => '開始 -15 分';

  @override
  String get calendarAdjustStartPlus => '開始 +15 分';

  @override
  String get calendarAdjustEndMinus => '結束 -15 分';

  @override
  String get calendarAdjustEndPlus => '結束 +15 分';

  @override
  String get calendarCopyToClipboardAction => '複製到剪貼簿';

  @override
  String calendarCopyLocation(Object location) {
    return '地點：$location';
  }

  @override
  String get calendarTaskCopied => '已複製任務';

  @override
  String get calendarTaskCopiedPasteInstructionPointer => '已複製任務。右鍵點擊日曆格以貼上。';

  @override
  String get calendarTaskCopiedPasteInstructionTouch => '已複製任務。長按日曆格以貼上。';

  @override
  String get calendarTaskCopiedClipboard => '任務已複製到剪貼簿';

  @override
  String get calendarCopyTask => '複製任務';

  @override
  String get calendarDeleteTask => '刪除任務';

  @override
  String get calendarSelectionNoneShort => '未選擇任務。';

  @override
  String get calendarSelectionMixedRecurrence => '任務的重複設定不同。變更將套用到所有選取的任務。';

  @override
  String get calendarSelectionNoTasksHint => '未選擇任務。請在行事曆中使用「選取」來挑選要編輯的任務。';

  @override
  String get calendarSelectionRemove => '從選取中移除';

  @override
  String get calendarAdvancedLabel => '進階';

  @override
  String get calendarTaskDetailsSection => '詳細資料';

  @override
  String get calendarTaskSortTooltip => '排序任務';

  @override
  String get calendarTaskSortManual => '手動';

  @override
  String get calendarTaskOrderSaveFailed => '無法儲存工作順序。';

  @override
  String get calendarReminderOrderSaveFailed => '無法儲存提醒順序。';

  @override
  String get calendarTaskSortDateAdded => '加入日期';

  @override
  String get calendarTaskSortImportance => '重要性';

  @override
  String get calendarUnscheduledTitle => '未排程的任務';

  @override
  String get calendarUnscheduledEmptyLabel => '目前沒有未排程的任務';

  @override
  String get calendarUnscheduledEmptyHint => '你新增的任務會顯示在這裡';

  @override
  String get calendarRemindersTitle => '提醒';

  @override
  String get calendarRemindersEmptyLabel => '尚未有提醒';

  @override
  String get calendarRemindersEmptyHint => '新增截止時間即可建立提醒';

  @override
  String get calendarNothingHere => '這裡還沒有內容';

  @override
  String get calendarTaskNotFound => '找不到任務';

  @override
  String get calendarDayEventsTitle => '當日事件';

  @override
  String get calendarDayEventsEmpty => '此日期沒有當天事件';

  @override
  String get calendarMonthEmpty => '本月沒有事件或會議';

  @override
  String get calendarMonthAgendaTitle => '會議和全日事件';

  @override
  String get calendarMonthAgendaDescription => '請在日檢視中查看已排程的任務。';

  @override
  String get calendarDayEventsAdd => '新增日程事件';

  @override
  String get accessibilityNewContactLabel => '聯絡地址';

  @override
  String get accessibilityNewContactHint => 'chan@example.com';

  @override
  String get accessibilityStartChat => '開始聊天';

  @override
  String get accessibilityStartChatHint => '提交此地址以開始對話。';

  @override
  String get accessibilityMessagesEmpty => '暫時沒有訊息';

  @override
  String get accessibilityMessageNoContent => '沒有訊息內容';

  @override
  String get accessibilityActionsTitle => '操作';

  @override
  String get accessibilityReadNewMessages => '閱讀新訊息';

  @override
  String get accessibilityUnreadSummaryDescription => '專注於有未讀訊息的對話';

  @override
  String get accessibilityStartNewChat => '開始新的聊天';

  @override
  String get accessibilityStartNewChatDescription => '選擇聯絡人或輸入地址';

  @override
  String get accessibilityInvitesTitle => '邀請';

  @override
  String get accessibilityPendingInvites => '待處理邀請';

  @override
  String get accessibilityAcceptInvite => '接受邀請';

  @override
  String get accessibilityInviteAccepted => '已接受邀請';

  @override
  String get accessibilityInviteDismissed => '已拒絕邀請';

  @override
  String get accessibilityInviteUpdateFailed => '無法更新邀請';

  @override
  String get accessibilityUnreadEmpty => '沒有未讀對話';

  @override
  String get accessibilityInvitesEmpty => '沒有待處理的邀請';

  @override
  String get accessibilityMessagesTitle => '訊息';

  @override
  String get accessibilityNoConversationSelected => '未選擇對話';

  @override
  String accessibilityMessagesWithContact(Object name) {
    return '$name 的訊息';
  }

  @override
  String accessibilityMessageLabel(
    Object sender,
    Object timestamp,
    Object body,
  ) {
    return '$sender 於 $timestamp：$body';
  }

  @override
  String get accessibilityMessageSent => '訊息已傳送。';

  @override
  String get accessibilityDiscardWarning => '再次離開即可捨棄未儲存的變更。';

  @override
  String get accessibilityDraftLoaded => '草稿已載入。按 Escape 離開或儲存以保留變更。';

  @override
  String accessibilityDraftLabel(Object id) {
    return '草稿 $id';
  }

  @override
  String accessibilityDraftLabelWithRecipients(Object recipients) {
    return '給 $recipients 的草稿';
  }

  @override
  String accessibilityDraftPreview(Object recipients, Object preview) {
    return '$recipients — $preview';
  }

  @override
  String accessibilityIncomingMessageStatus(Object sender, Object time) {
    return '來自 $sender 的新訊息，時間 $time';
  }

  @override
  String accessibilityAttachmentWithName(Object filename) {
    return '附件：$filename';
  }

  @override
  String get accessibilityAttachmentGeneric => '附件';

  @override
  String get accessibilityUploadAvailable => '可用的上傳';

  @override
  String get accessibilityUnknownContact => '未知聯絡人';

  @override
  String get accessibilityChooseContact => '選擇聯絡人';

  @override
  String get accessibilityUnreadConversations => '未讀對話';

  @override
  String get accessibilityStartNewAddress => '輸入新地址';

  @override
  String accessibilityConversationWith(Object name) {
    return '與 $name 的對話';
  }

  @override
  String get accessibilityConversationLabel => '對話';

  @override
  String get accessibilityDialogLabel => '無障礙操作對話框';

  @override
  String get accessibilityDialogHint =>
      '按 Tab 查看捷徑說明，在清單中使用方向鍵，按住 Shift 加方向鍵切換群組，或按 Escape 離開。';

  @override
  String get accessibilityNoActionsAvailable => '目前沒有可用的操作';

  @override
  String accessibilityBreadcrumbLabel(
    Object position,
    Object total,
    Object label,
  ) {
    return '第 $position/$total 步：$label。啟用以跳至此步驟。';
  }

  @override
  String get accessibilityShortcutOpenMenu => '開啟選單';

  @override
  String get accessibilityShortcutBack => '後退一步或關閉';

  @override
  String get accessibilityShortcutNextFocus => '下一個焦點目標';

  @override
  String get accessibilityShortcutPreviousFocus => '上一個焦點目標';

  @override
  String get accessibilityShortcutActivateItem => '啟用項目';

  @override
  String get accessibilityShortcutNextItem => '下一個項目';

  @override
  String get accessibilityShortcutPreviousItem => '上一個項目';

  @override
  String get accessibilityShortcutNextGroup => '下一個群組';

  @override
  String get accessibilityShortcutPreviousGroup => '上一個群組';

  @override
  String get accessibilityShortcutFirstItem => '第一個項目';

  @override
  String get accessibilityShortcutLastItem => '最後一個項目';

  @override
  String get shortcutEnableTitle => '啟用鍵盤快捷鍵？';

  @override
  String get shortcutEnableDescription => '在此裝置上啟用快捷鍵並立即執行指令。你可以在設定中更改快捷鍵。';

  @override
  String get shortcutEnable => '啟用';

  @override
  String get shortcutKeepOff => '保持關閉';

  @override
  String get shortcutRestore => '還原預設值';

  @override
  String get shortcutUnassigned => '未指定';

  @override
  String get shortcutRecord => '按下組合鍵。按 Esc 取消。';

  @override
  String get shortcutReserved => '請選擇 Ctrl 或 ⌘ 加字母或數字的其他組合。';

  @override
  String get shortcutDuplicate => '此快捷鍵已被使用。';

  @override
  String get shortcutNavigation => '鍵盤導覽';

  @override
  String get shortcutZoomReset => '重設縮放';

  @override
  String get accessibilityKeyboardShortcutsTitle => '鍵盤捷徑';

  @override
  String accessibilityKeyboardShortcutAnnouncement(Object description) {
    return '鍵盤捷徑：$description';
  }

  @override
  String get accessibilityTextFieldHint => '輸入文字。按 Tab 前進，或按 Escape 返回或關閉選單。';

  @override
  String get accessibilityLoadingLabel => '載入中';

  @override
  String get accessibilityComposerPlaceholder => '輸入訊息';

  @override
  String accessibilityRecipientLabel(Object name) {
    return '收件人 $name';
  }

  @override
  String get accessibilityRecipientRemoveHint => '按退格或刪除鍵移除';

  @override
  String get accessibilityMessageActionsLabel => '訊息操作';

  @override
  String get accessibilityMessageActionsHint => '儲存為草稿或傳送此訊息';

  @override
  String accessibilityMessagePosition(Object position, Object total) {
    return '第 $position 則訊息，共 $total 則';
  }

  @override
  String get accessibilityNoMessages => '沒有訊息';

  @override
  String accessibilityMessageMetadata(Object sender, Object timestamp) {
    return '來自 $sender 於 $timestamp';
  }

  @override
  String accessibilityMessageFrom(Object sender) {
    return '來自 $sender';
  }

  @override
  String get accessibilityMessageNavigationHint =>
      '使用方向鍵在訊息間移動。按住 Shift 加方向鍵切換群組。按 Escape 離開。';

  @override
  String accessibilitySectionSummary(Object section, Object count) {
    return '$section 區塊，包含 $count 項';
  }

  @override
  String accessibilityActionListLabel(Object count) {
    return '操作清單，共 $count 項';
  }

  @override
  String get accessibilityActionListHint =>
      '使用方向鍵移動，按住 Shift 加方向鍵切換群組，Home/End 跳轉，Enter 啟用，Escape 離開。';

  @override
  String accessibilityActionItemPosition(
    Object position,
    Object total,
    Object section,
  ) {
    return '$section 中的第 $position 個項目，共 $total 個';
  }

  @override
  String get accessibilityActionReadOnlyHint => '使用方向鍵瀏覽清單';

  @override
  String get accessibilityActionActivateHint => '按 Enter 啟用';

  @override
  String get accessibilityDismissHighlight => '關閉提示';

  @override
  String get accessibilityNeedsAttention => '需要注意';

  @override
  String get profileJumpToTop => '返回頂部';

  @override
  String get settingsWebsiteLabel => '網站';

  @override
  String get settingsDonateLabel => '捐贈';

  @override
  String get settingsSupportAxichat => '支持 Axichat';

  @override
  String get settingsDonationDescription => '捐贈有助於維護 Axichat 和維持伺服器運作。';

  @override
  String get settingsDonationDonated => '我已捐贈';

  @override
  String get settingsDonationThanks => '感謝您支持 Axichat！';

  @override
  String get settingsDonationHidden => '您仍可在 Axichat 網站或設定 → 關於 → 捐贈中捐贈。';

  @override
  String get profileFeedbackPromptTitle => '請協助我們改進 Axichat';

  @override
  String get profileFeedbackReadAll => '我們會閱讀所有回饋。';

  @override
  String get profileFeedbackIssueQuestion => 'Axichat 中有沒有令人困擾或無法正常運作的地方？';

  @override
  String get profileFeedbackFeatureQuestion => '有沒有你希望新增的功能？';

  @override
  String get profileFeedbackAction => '回饋';

  @override
  String get profileFeedbackAlreadyResponded => '已回覆';

  @override
  String get profileFeedbackHide => '隱藏';

  @override
  String get profileFeedbackDontAskAgain => '不再詢問';

  @override
  String get profileFeedbackAnswerPlaceholder => '輸入回饋';

  @override
  String get profileFeedbackAnswerRequired => '請至少回答一個問題再傳送。';

  @override
  String get profileFeedbackEmailSubject => 'Axichat 回饋';

  @override
  String get profileFeedbackThankYou => '感謝你協助我們改進 Axichat！';

  @override
  String get profileFeedbackSendFailed => '無法傳送回饋。';

  @override
  String get settingsMastodonLabel => 'Mastodon';

  @override
  String get settingsGithubLabel => 'GitHub';

  @override
  String get profileJidDescription =>
      '這是你的 Jabber ID，由使用者名稱與網域組成，是你在 XMPP 網路上的唯一地址。';

  @override
  String get profileResourceDescription =>
      '這是你的 XMPP 資源。每台裝置都有自己的資源，因此手機與桌機的在線狀態可能不同。';

  @override
  String get profileStatusPlaceholder => '狀態訊息';

  @override
  String get profileArchives => '查看封存';

  @override
  String get profileEditAvatar => '編輯頭像';

  @override
  String get profileLinkedEmailAccounts => '電郵帳戶';

  @override
  String get externalEmailAccountsTitle => '已連接的電郵帳戶';

  @override
  String get externalEmailAccountsDescription => '在 Axichat 中閱讀和管理你現有的郵件。';

  @override
  String get externalEmailAccountsDeviceNotice => '請在每部使用的裝置上分別連接每個帳戶。';

  @override
  String get externalEmailAccountsEmpty => '此裝置尚未連接任何外部電郵帳戶。';

  @override
  String get externalEmailAccountAdd => '連接電郵帳戶';

  @override
  String get externalEmailAccountUpdatePassword => '編輯帳戶設定';

  @override
  String get externalEmailAccountAddressLabel => '電郵地址';

  @override
  String get externalEmailAccountAppPasswordLabel => '應用程式密碼';

  @override
  String get externalEmailAccountAppPasswordDescription =>
      '請在郵件服務供應商的安全設定中建立應用程式密碼。平常使用的帳戶密碼可能無法使用。';

  @override
  String get externalEmailAccountGmailAppPasswordDescription =>
      '如果使用 Gmail，請開啟兩步驗證，並在 Google 帳戶的安全設定中為 Axichat 建立一個 16 位應用程式密碼。';

  @override
  String get externalEmailAccountStatusConnected => '已連接';

  @override
  String get externalEmailAccountStatusAuthenticationRequired => '需要登入';

  @override
  String get externalEmailAccountRemoveTitle => '從此裝置移除電郵帳戶？';

  @override
  String externalEmailAccountRemoveMessage(String account) {
    return 'Axichat 將不再在此裝置上連接 $account。已匯入 Axichat 的郵件會保留在本機歷史記錄中。服務供應商的郵箱和其他裝置上的連接不會改變。';
  }

  @override
  String get externalEmailAccountInvalidAddress => '請輸入有效的電郵地址。';

  @override
  String get externalEmailAccountMissingPassword => '請輸入供應商要求的密碼。';

  @override
  String get externalEmailAccountDuplicate => '此電郵帳戶已在此裝置上連接。';

  @override
  String get externalEmailAccountPrincipalAddress => '請連接主 Axichat 帳戶以外的帳戶。';

  @override
  String get externalEmailAccountAuthenticationFailed =>
      '供應商拒絕了登入。請檢查登入名稱、密碼及供應商的設定說明。';

  @override
  String get externalEmailAccountConfigurationFailed =>
      'Axichat 無法設定此電郵帳戶。請檢查郵件服務供應商的設定，然後再試。';

  @override
  String get externalEmailAccountUnavailable => '目前無法連接外部電郵帳戶。';

  @override
  String chatExternalMailboxReceivedAt(String mailbox) {
    return '接收郵箱：$mailbox';
  }

  @override
  String chatExternalMailboxSender(String mailbox, String sender) {
    return '接收郵箱：$mailbox · 回覆帳戶：$sender';
  }

  @override
  String chatExternalMailboxReadOnlyTitle(String mailbox) {
    return '透過 $mailbox 接收';
  }

  @override
  String get chatExternalMailboxReadOnlyDescription =>
      '目前無法從此郵箱傳送。您可以在另一個聊天中使用主要帳戶。';

  @override
  String get chatExternalMailboxUpgrade => '升級';

  @override
  String chatExternalMailboxNotLinked(String mailbox) {
    return '僅限已傳送的訊息 · 在此裝置上連接 $mailbox，即可接收郵件並查看歷史記錄。';
  }

  @override
  String chatExternalMailboxReadOnly(String mailbox) {
    return '目前方案下，在 $mailbox 收到的郵件為唯讀。';
  }

  @override
  String chatExternalMailboxReplyFromPrincipal(String principal) {
    return '從 $principal 回覆';
  }

  @override
  String draftExternalSenderUnavailable(String sender, String principal) {
    return '請重新連接 $sender 以傳送此草稿，或切換至 $principal。';
  }

  @override
  String get profileBlocklistTitle => '封鎖名單';

  @override
  String get profileChangePassword => '更改密碼';

  @override
  String get profileDeleteAccount => '刪除帳戶';

  @override
  String profileExportActionLabel(Object label) {
    return '匯出$label';
  }

  @override
  String get profileExportXmppMessagesLabel => 'XMPP 訊息';

  @override
  String get profileExportXmppContactsLabel => 'XMPP 聯絡人';

  @override
  String get profileExportEmailMessagesLabel => '電子郵件 (.eml)';

  @override
  String get profileExportEmailContactsLabel => '電子郵件聯絡人';

  @override
  String profileExportShareText(Object label) {
    return 'Axichat 匯出：$label';
  }

  @override
  String profileExportShareSubject(Object label) {
    return 'Axichat $label 匯出';
  }

  @override
  String profileExportReadyMessage(Object label) {
    return '$label 匯出已儲存。';
  }

  @override
  String profileExportEmptyMessage(Object label) {
    return '沒有可匯出的$label。';
  }

  @override
  String profileExportFailedMessage(Object label) {
    return '無法匯出$label。';
  }

  @override
  String profileExportTooLargeForDeviceMessage(Object label) {
    return '$label 匯出檔案太大，無法儲存在此裝置上。';
  }

  @override
  String profileExportIncompleteMessage(Object label) {
    return '$label匯出已儲存，但有警告。部分電子郵件內容或附件未包含在內；請查看 ZIP 中的 warnings.txt。';
  }

  @override
  String get profileMessageExportWarningTitle => '匯出訊息';

  @override
  String get profileMessageExportWarningMessage => '訊息匯出未加密，可能會被其他應用程式或雲端服務讀取。';

  @override
  String profileExportShareUnsupportedMessage(Object label, Object path) {
    return '此平台不支援分享。$label 匯出已儲存至 $path。';
  }

  @override
  String get profileExportCopyPathAction => '複製路徑';

  @override
  String get profileExportPathCopiedMessage => '匯出路徑已複製到剪貼簿。';

  @override
  String get profileExportFormatTitle => '選擇匯出格式';

  @override
  String get profileExportFormatCsvTitle => 'CSV (.csv)';

  @override
  String get profileExportFormatCsvSubtitle => '適用於大多數通訊錄。';

  @override
  String get profileExportFormatVcardTitle => 'vCard (.vcf)';

  @override
  String get profileExportFormatVcardSubtitle => '標準聯絡人名片。';

  @override
  String get profileExportCsvHeaderName => '姓名';

  @override
  String get profileExportCsvHeaderAddress => '地址';

  @override
  String get profileExportContactsFilenameFallback => '聯絡人';

  @override
  String get termsAcceptLabel => '我接受條款與條件';

  @override
  String get termsAgreementPrefix => '你同意我們的';

  @override
  String get termsAgreementTerms => '條款';

  @override
  String get termsAgreementAnd => ' 和 ';

  @override
  String get termsAgreementPrivacy => '隱私';

  @override
  String get termsAgreementError => '你必須接受條款與條件';

  @override
  String get commonContinue => '繼續';

  @override
  String get commonDelete => '刪除';

  @override
  String get commonSave => '儲存';

  @override
  String get commonRetry => '重試';

  @override
  String get commonRemove => '移除';

  @override
  String get commonSend => '傳送';

  @override
  String get commonDismiss => '關閉';

  @override
  String get settingsButtonLabel => '設定';

  @override
  String get settingsSectionAccount => '帳號';

  @override
  String get settingsSectionData => '資料';

  @override
  String get settingsSectionImportant => '重要';

  @override
  String get settingsSectionAppearance => '外觀';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionSecurity => '安全性';

  @override
  String get settingsSyncStatusNotSynced => '未同步';

  @override
  String get settingsSaveStatusNotSaved => '未儲存';

  @override
  String get settingsSyncStatusDeviceOnly => '僅此裝置';

  @override
  String get settingsSyncStatusSyncing => '正在同步';

  @override
  String settingsOverridesList(Object chats) {
    return '使用不同設定的聊天：$chats';
  }

  @override
  String get settingsOverridesResetAll => '重設聊天自訂設定';

  @override
  String get settingsSyncFailureMessage => '設定已儲存在本機，但同步失敗。';

  @override
  String get settingsLanguage => '語言';

  @override
  String get settingsThemeMode => '主題模式';

  @override
  String get settingsThemeModeSystem => '系統';

  @override
  String get settingsThemeModeLight => '淺色';

  @override
  String get settingsThemeModeDark => '深色';

  @override
  String get settingsColorScheme => '配色方案';

  @override
  String get settingsAppIcon => '應用程式圖示';

  @override
  String get settingsAppIconWhiteOnBlack => '黑底白色';

  @override
  String get settingsAppIconBlackOnWhite => '白底黑色';

  @override
  String get settingsAppIconChangeFailure => '無法更改應用程式圖示。';

  @override
  String get settingsMessageAlignment => '訊息對齊方式';

  @override
  String get settingsMessageAlignmentAlternating => '左右對齊';

  @override
  String get settingsMessageAlignmentLeft => '全部靠左';

  @override
  String get settingsMessageTextSize => '訊息文字大小';

  @override
  String settingsMessageTextSizeOption(int size) {
    return '${size}px';
  }

  @override
  String get settingsColorfulAvatars => '彩色頭像';

  @override
  String get settingsColorfulAvatarsDescription => '為每個頭像產生不同的背景顏色。';

  @override
  String get settingsLowMotion => '減少動態效果';

  @override
  String get settingsLowMotionDescription => '暫停裝飾性動畫，同時遵循系統設定。';

  @override
  String get settingsSyncNotices => '左下角進度浮層';

  @override
  String get settingsSyncNoticesDescription => '背景同步狀態。加密和操作回饋仍會顯示。';

  @override
  String get settingsSyncNoticesAll => '顯示全部';

  @override
  String get settingsSyncNoticesErrors => '僅顯示錯誤';

  @override
  String get settingsSyncNoticesHidden => '全部隱藏';

  @override
  String get settingsSectionChats => '聊天偏好';

  @override
  String get settingsSectionEmail => '電郵偏好';

  @override
  String get settingsSectionAbout => '關於';

  @override
  String get settingsAboutAxichat => '關於 Axichat';

  @override
  String get settingsAboutLegalese =>
      'Copyright (C) 2025 Axichat LLC\n\n本程式是自由軟件：你可以根據自由軟件基金會發布的 GNU Affero 通用公共許可證條款重新分發和/或修改它，可以選擇許可證第 3 版，或（由你選擇）任何後續版本。\n\n本程式的發布是希望它有用，但不提供任何擔保；甚至不提供適銷性或特定用途適用性的默示擔保。詳情請參見 GNU Affero 通用公共許可證。\n\n你應該已經隨本程式收到 GNU Affero 通用公共許可證的副本。如果沒有，請參見 <https://www.gnu.org/licenses/>。';

  @override
  String get settingsTermsLabel => '條款';

  @override
  String get settingsPrivacyLabel => '私隱';

  @override
  String get settingsLicenseAgpl => 'AGPLv3';

  @override
  String get settingsMuteAllNotifications => '靜音所有通知';

  @override
  String get settingsMuteAllNotificationsDescription => '在此裝置上關閉聊天和電郵通知。';

  @override
  String get settingsMuteChatNotifications => '靜音聊天通知';

  @override
  String get settingsMuteChatNotificationsDescription => '在此裝置上停止接收聊天訊息通知。';

  @override
  String get settingsMuteEmailNotifications => '靜音電郵通知';

  @override
  String get settingsMuteEmailNotificationsDescription => '在此裝置上停止接收電郵訊息通知。';

  @override
  String get settingsMuteNotifications => '靜音通知';

  @override
  String get settingsMuteNotificationsDescription => '停止接收訊息通知。';

  @override
  String get settingsNotificationPreviews => '通知預覽';

  @override
  String get settingsNotificationPreviewsDescription => '在通知和鎖定畫面上顯示訊息內容。';

  @override
  String get settingsChatReadReceipts => '傳送聊天已讀回條';

  @override
  String get settingsChatReadReceiptsDescription =>
      '開啟後，在應用處於活動狀態時開啟聊天會為可見訊息傳送已讀回條。';

  @override
  String get settingsChatSendOnEnter => '按 Enter 傳送聊天訊息';

  @override
  String get settingsChatSendOnEnterDescription =>
      '開啟後，按 Enter 傳送聊天訊息；按 Shift+Enter 插入新行。';

  @override
  String get settingsEmailReadReceipts => '傳送電郵已讀回條';

  @override
  String get settingsEmailReadReceiptsDescription =>
      '開啟後，在應用處於活動狀態時開啟電郵聊天會為可見訊息傳送已讀回條（MDN）。';

  @override
  String get settingsEmailSenderDisplayName => '電郵寄件人名稱';

  @override
  String get settingsEmailSenderDisplayNameDescription =>
      '收件人可在「寄件人」欄位中看到的名稱。這不會更改你的電郵地址。';

  @override
  String get externalEmailSenderNameDefaultHint => '留空後，寄件者只會顯示電郵地址。';

  @override
  String externalEmailSenderNameSaved(String displayName) {
    return '已儲存的寄件人名稱：$displayName';
  }

  @override
  String get externalEmailSenderAddressOnly => '只顯示電郵地址';

  @override
  String settingsEmailSenderDisplayNameCurrent(String displayName) {
    return '偏好：$displayName';
  }

  @override
  String get settingsEmailSenderDisplayNameEdit => '編輯';

  @override
  String get settingsEmailSenderDisplayNameDialogTitle => '電郵寄件人名稱';

  @override
  String get settingsEmailSenderDisplayNameDialogDescription =>
      '選擇用於外寄電郵的寄件人名稱。';

  @override
  String get settingsEmailSenderDisplayNamePlaceholder => '全名';

  @override
  String get settingsEmailSenderDisplayNameReset => '使用地址預設值';

  @override
  String get settingsEmailSenderDisplayNameInvalid => '請輸入寄件人名稱。';

  @override
  String settingsEmailSenderDisplayNameTooLong(int max, String unit) {
    return '寄件者名稱不可超過 $max $unit。';
  }

  @override
  String get settingsEmailSenderDisplayNameApplyFailure => '無法更新寄件人名稱。請再試一次。';

  @override
  String get settingsEmailSenderDisplayNameReadFailure => '無法載入已儲存的寄件人姓名。';

  @override
  String get settingsEmailSenderDisplayNameUnconfirmed =>
      '無法確認是否儲存成功。請重新整理以查看已儲存的姓名。';

  @override
  String get settingsEmailSenderDisplayNameNotApplied => '未套用';

  @override
  String get settingsEmailSendOnEnter => '按 Enter 傳送電郵訊息';

  @override
  String get settingsEmailSendOnEnterDescription =>
      '開啟後，按 Enter 傳送電郵訊息；按 Shift+Enter 插入新行。';

  @override
  String get settingsEmailSendConfirmation => '傳送電郵前確認';

  @override
  String get settingsEmailSendConfirmationDescription =>
      '每次傳送電郵前顯示包含收件人和內文的檢查提示。';

  @override
  String get settingsEmailComposerWatermark => '加入「Sent from Axichat」';

  @override
  String get settingsEmailComposerWatermarkDescription => '在新郵件中預填可編輯或移除的文字。';

  @override
  String get settingsTypingIndicators => '傳送輸入指示';

  @override
  String get settingsTypingIndicatorsDescription => '讓聊天中的其他人看到你正在輸入。';

  @override
  String get authCustomServerTitle => '自訂伺服器';

  @override
  String get authCustomServerDescription =>
      '選擇帳戶網域。留空則使用 axi.im。若使用自訂伺服器，請輸入其網域；設定步驟見 https://github.com/axichat/selfhost。';

  @override
  String get authCustomServerSignupDescription =>
      '輸入要註冊的自訂伺服器網域。自訂伺服器必須先按照 https://github.com/axichat/selfhost 設定，此應用程式才能在其上建立帳戶。';

  @override
  String get authCustomServerLinkAccounts =>
      '如需使用已有的聊天或電郵帳戶，請先登入 Axichat，再開啟「設定 → 帳戶」，選擇「連接現有聊天帳戶」或「連接現有電郵帳戶」。';

  @override
  String get authCustomServerDomainOrIp => '網域';

  @override
  String get authCustomServerXmppLabel => 'XMPP';

  @override
  String get authCustomServerSmtpLabel => 'SMTP';

  @override
  String get authCustomServerUseDns => '使用 DNS';

  @override
  String get authCustomServerUseSrv => '使用 SRV';

  @override
  String get authCustomServerRequireDnssec => '需要 DNSSEC';

  @override
  String get authCustomServerXmppHostPlaceholder => 'XMPP 主機（可選）';

  @override
  String get authCustomServerPortPlaceholder => '連接埠';

  @override
  String get authCustomServerSmtpHostPlaceholder => 'SMTP 主機（可選）';

  @override
  String get authCustomServerImapHostPlaceholder => 'IMAP 主機（可選）';

  @override
  String get authCustomServerApiPortPlaceholder => 'API 連接埠';

  @override
  String get authCustomServerEmailProvisioningUrlPlaceholder =>
      '電郵開通服務 URL（可選）';

  @override
  String get authCustomServerEmailPublicTokenPlaceholder => '電郵公開代幣（可選）';

  @override
  String get authCustomServerReset => '重設為 axi.im';

  @override
  String get authCustomServerOpenSettings => '開啟自訂伺服器設定';

  @override
  String get authCustomServerAdvancedHint => '進階伺服器選項會保持隱藏，直到你點擊使用者名稱的後綴。';

  @override
  String get authUnregisterTitle => '註銷';

  @override
  String get authUnregisterConfirmTitle => '刪除帳號？';

  @override
  String get authUnregisterConfirmMessage => '這將永久刪除你的帳號和本機資料。此操作無法復原。';

  @override
  String get authUnregisterConfirmAction => '刪除帳號';

  @override
  String get authUnregisterProgressLabel => '正在等待刪除帳戶';

  @override
  String get authPasswordPlaceholder => '密碼';

  @override
  String get authPasswordCurrentPlaceholder => '舊密碼';

  @override
  String get authPasswordNewPlaceholder => '新密碼';

  @override
  String get authPasswordConfirmNewPlaceholder => '確認新密碼';

  @override
  String get authDeviceOnlyPasswordManagedChangeHint =>
      '此帳戶使用由裝置管理的密碼。此裝置不需要目前密碼。';

  @override
  String get authDeviceOnlyPasswordManagedDeleteHint =>
      '此帳戶使用由裝置管理的密碼。Axichat 會自動使用它來確認刪除。';

  @override
  String get authChangePasswordProgressLabel => '正在等待變更密碼';

  @override
  String get authLogoutTitle => '登出';

  @override
  String get authLogoutNormal => '登出';

  @override
  String get authLogoutNormalDescription => '登出此帳戶。';

  @override
  String get authLogoutInProgressDescription => '正在完成登出。請稍候。';

  @override
  String get authLogoutBurn => '銷毀帳戶';

  @override
  String get authLogoutBurnDescription => '登出並清除此帳戶的本機資料。';

  @override
  String get chatAttachmentBlockedTitle => '附件已被阻擋';

  @override
  String get chatEmailImageBlockedLabel => '圖片已被阻擋';

  @override
  String get chatEmailImageFailedLabel => '圖片載入失敗';

  @override
  String get chatEmailLoadImagesButton => '載入圖片';

  @override
  String get chatEmailInteractiveContentBlockedLabel => '為安全起見，互動內容已被封鎖';

  @override
  String get chatEmailUnblockInteractiveContentButton => '解除封鎖';

  @override
  String emailReplyAttribution(String sender, String timestamp) {
    return '在 $timestamp，$sender 寫道：';
  }

  @override
  String emailReplySenderAttribution(String sender) {
    return '$sender 寫道：';
  }

  @override
  String get chatEmailExpandQuoted => '展開引用';

  @override
  String get chatEmailCollapseQuoted => '收起引用';

  @override
  String get chatEmailViewOriginalButton => '查看原始電郵';

  @override
  String get chatEmailViewingOriginalButton => '正在查看原始電郵';

  @override
  String get chatEmailOriginalContentConfirmTitle => '查看原始電郵？';

  @override
  String get chatEmailOriginalContentConfirmMessage =>
      '查看原始電郵會使用寄件人的原始 HTML。Axichat 仍會封鎖指令碼，遠端圖片仍遵循你的圖片設定，但連結和遠端內容可能暴露追蹤或不安全目的地。';

  @override
  String get chatEmailInlineImagesUnsupportedLabel => '部分內嵌電郵圖片無法顯示。';

  @override
  String get chatAttachmentBlockedDescription => '僅在你信任未知聯絡人時才載入附件。你同意後我們才會擷取。';

  @override
  String get chatAttachmentLoad => '載入附件';

  @override
  String get chatAttachmentUnavailable => '附件無法使用';

  @override
  String get chatAttachmentSendFailed => '無法傳送附件。';

  @override
  String get chatAttachmentRetryUpload => '重試上傳';

  @override
  String get chatAttachmentRemoveAttachment => '移除附件';

  @override
  String get chatAttachmentStatusUploading => '正在上傳附件…';

  @override
  String get chatAttachmentStatusQueued => '等待傳送';

  @override
  String get chatAttachmentStatusFailed => '上傳失敗';

  @override
  String get chatAttachmentLoading => '正在載入附件';

  @override
  String chatAttachmentLoadingProgress(Object percent) {
    return '正在載入 $percent';
  }

  @override
  String get chatAttachmentDownload => '下載附件';

  @override
  String get commonDownload => '下載';

  @override
  String get chatAttachmentPreview => '預覽';

  @override
  String get attachmentPreviewUnavailable => '無法預覽此檔案。';

  @override
  String get chatAttachmentDownloadAndPreview => '下載並預覽';

  @override
  String get chatAttachmentDownloadAndOpen => '下載並開啟';

  @override
  String get chatAttachmentDownloadAndSave => '下載並儲存';

  @override
  String get chatAttachmentDownloadAndShare => '下載並分享';

  @override
  String get chatAttachmentExportTitle => '儲存附件？';

  @override
  String get chatAttachmentExportMessage =>
      '這會把附件複製到共享儲存空間。匯出內容未加密，可能會被其他應用程式讀取。繼續？';

  @override
  String get chatAttachmentExportConfirm => '儲存';

  @override
  String get chatAttachmentExportCancel => '取消';

  @override
  String get chatMediaMetadataWarningTitle => '媒體可能包含中繼資料';

  @override
  String get chatMediaMetadataWarningMessage => '相片和影片可能包含位置及裝置資訊。繼續？';

  @override
  String get chatNotificationPreviewOptionInherit => '使用應用程式設定';

  @override
  String get chatNotificationPreviewOptionShow => '一律顯示預覽';

  @override
  String get chatNotificationPreviewOptionHide => '一律隱藏預覽';

  @override
  String get chatNotificationBehaviorOptionInherit => '繼承全域';

  @override
  String get chatNotificationBehaviorOptionMute => '靜音此聊天';

  @override
  String get chatNotificationBehaviorOptionAlwaysNotify => '一律通知此聊天';

  @override
  String chatSettingInheritOption(Object value) {
    return '繼承（$value）';
  }

  @override
  String get chatSettingStateOn => '開';

  @override
  String get chatSettingStateOff => '關';

  @override
  String get chatAttachmentUnavailableDevice => '此裝置上已無法取得該附件';

  @override
  String get chatAttachmentInvalidLink => '無效的附件連結';

  @override
  String chatAttachmentOpenFailed(Object target) {
    return '無法開啟 $target';
  }

  @override
  String get chatAttachmentTypeMismatchTitle => '附件類型不相符';

  @override
  String chatAttachmentTypeMismatchMessage(Object declared, Object detected) {
    return '此附件顯示為 $declared，但檔案看起來像 $detected。開啟可能不安全。要繼續嗎？';
  }

  @override
  String get chatAttachmentTypeMismatchConfirm => '仍要開啟';

  @override
  String get chatAttachmentHighRiskTitle => '可能不安全的檔案';

  @override
  String get chatAttachmentHighRiskMessage =>
      '此檔案類型在開啟時可能有風險。建議先儲存並掃描後再開啟。要繼續嗎？';

  @override
  String get chatAttachmentUnknownSize => '大小未知';

  @override
  String get chatAttachmentOnThisDevice => '在此裝置上';

  @override
  String get chatAttachmentNotDownloadedYet => '尚未下載';

  @override
  String chatAttachmentErrorTooltip(Object message, Object fileName) {
    return '$message（$fileName）';
  }

  @override
  String get chatAttachmentMenuHint => '開啟選單以取得更多動作。';

  @override
  String get accessibilityActionsLabel => '無障礙操作';

  @override
  String accessibilityActionsShortcutTooltip(Object shortcut) {
    return '無障礙操作（$shortcut）';
  }

  @override
  String get shorebirdUpdateAvailable => '有可用更新：請登出並重新啟動應用程式。';

  @override
  String get updatePromptTitle => '有可用更新';

  @override
  String get updatePromptStoreMessage => 'Axichat 有新版本可用。立即更新以安裝最新版本。';

  @override
  String updatePromptStoreMessageVersion(String version) {
    return 'Axichat $version 版本可用。立即更新以安裝最新版本。';
  }

  @override
  String get updatePromptPatchReadyTitle => '修補程式已準備好';

  @override
  String get updatePromptPatchReadyMessage =>
      '最新 Axichat 修補程式已準備好。重新啟動應用程式以套用。';

  @override
  String get updateStatusStoreAvailable => '有可用更新';

  @override
  String updateStatusStoreAvailableVersion(String version) {
    return '有可用更新：v$version';
  }

  @override
  String get updateStatusPatchReady => '修補程式已準備好：重新啟動應用程式以套用';

  @override
  String get updateStatusInProgress => '正在更新。';

  @override
  String get updateActionShowStatus => '查看更新狀態';

  @override
  String get updateActionUpdate => '更新';

  @override
  String get updateActionLater => '稍後';

  @override
  String get updateActionOk => '確定';

  @override
  String get updateActionFailed => '無法開始更新。';

  @override
  String get updateActionOpenFailed => '無法開啟更新頁面。';

  @override
  String get updateActionDeclined => '更新已被拒絕。';

  @override
  String get calendarEditTaskTitle => '編輯任務';

  @override
  String get calendarEditUnsavedChangesTitle => '未儲存的變更';

  @override
  String get calendarEditUnsavedChangesMessage => '關閉此任務前儲存變更？';

  @override
  String get calendarEditDiscardChanges => '放棄';

  @override
  String get calendarDateTimeLabel => '日期與時間';

  @override
  String get calendarSelectDate => '選擇日期';

  @override
  String get calendarSelectTime => '選擇時間';

  @override
  String get calendarDurationLabel => '時長';

  @override
  String get calendarSelectDuration => '選擇時長';

  @override
  String get calendarCriticalPathRepeatConflict =>
      '關鍵路徑中的工作不能重複。請關閉重複，或從所有使用中的關鍵路徑移除此工作。';

  @override
  String get calendarAddToCriticalPath => '新增到關鍵路徑';

  @override
  String get calendarNoCriticalPathMembership => '不在任何關鍵路徑中';

  @override
  String get calendarGuestTitle => '訪客行事曆';

  @override
  String get calendarGuestBanner => '訪客模式 - 不同步';

  @override
  String get calendarGuestModeLabel => '訪客模式';

  @override
  String get calendarGuestModeDescription => '登入以同步任務並啟用提醒。';

  @override
  String get calendarNoTasksForDate => '此日期沒有任務';

  @override
  String get calendarTapToCreateTask => '點擊 + 建立新任務';

  @override
  String get calendarQuickStats => '快速統計';

  @override
  String get calendarDueReminders => '到期提醒';

  @override
  String get calendarNextTaskLabel => '下一個任務';

  @override
  String get calendarNone => '無';

  @override
  String get calendarViewLabel => '檢視';

  @override
  String get calendarViewDay => '日';

  @override
  String get calendarBackToDayView => '返回日檢視';

  @override
  String get calendarViewWeek => '週';

  @override
  String get calendarViewMonth => '月';

  @override
  String get calendarPreviousDate => '前一日期';

  @override
  String get calendarNextDate => '下一日期';

  @override
  String calendarPreviousUnit(Object unit) {
    return '上一個$unit';
  }

  @override
  String calendarNextUnit(Object unit) {
    return '下一個$unit';
  }

  @override
  String get calendarToday => '今天';

  @override
  String get calendarUndo => '復原';

  @override
  String get calendarRedo => '重做';

  @override
  String get calendarOpeningCreator => '正在開啟任務建立器...';

  @override
  String calendarWeekOf(Object date) {
    return '本週 $date';
  }

  @override
  String get calendarStatusCompleted => '已完成';

  @override
  String get calendarStatusOverdue => '已過期';

  @override
  String get calendarStatusDueSoon => '即將到期';

  @override
  String get calendarStatusPending => '待處理';

  @override
  String get calendarTaskCompletedMessage => '任務已完成！';

  @override
  String get calendarTaskUpdatedMessage => '任務已更新！';

  @override
  String get calendarErrorTitle => '錯誤';

  @override
  String get calendarErrorTaskNotFound => '找不到任務';

  @override
  String get calendarErrorTitleEmpty => '標題不能為空';

  @override
  String get calendarErrorTitleTooLong => '標題過長';

  @override
  String get calendarErrorDescriptionTooLong => '描述過長';

  @override
  String get calendarErrorInputInvalid => '輸入無效';

  @override
  String get calendarErrorAddFailed => '新增任務失敗';

  @override
  String get calendarErrorUpdateFailed => '更新任務失敗';

  @override
  String get calendarErrorDeleteFailed => '刪除任務失敗';

  @override
  String get calendarErrorNetwork => '網路錯誤';

  @override
  String get calendarErrorStorage => '儲存錯誤';

  @override
  String get calendarErrorUnknown => '未知錯誤';

  @override
  String get commonConfirm => '確認';

  @override
  String get commonOpen => '開啟';

  @override
  String get commonSelect => '選擇';

  @override
  String get commonExport => '匯出';

  @override
  String get commonFavorite => '收藏';

  @override
  String get commonUnfavorite => '取消收藏';

  @override
  String get commonArchive => '封存';

  @override
  String get commonUnarchive => '取消封存';

  @override
  String get commonShow => '顯示';

  @override
  String get chatMessageViewHtmlAction => '顯示 HTML';

  @override
  String get chatMessageShowTextAction => '顯示文字';

  @override
  String get commonHide => '隱藏';

  @override
  String get blocklistBlockUser => '封鎖用戶';

  @override
  String get blocklistWaitingForUnblock => '等待解除封鎖';

  @override
  String get blocklistUnblockAll => '全部解除封鎖';

  @override
  String get blocklistUnblock => '解除封鎖';

  @override
  String get blocklistBlock => '封鎖';

  @override
  String get blocklistAddTooltip => '加入封鎖清單';

  @override
  String get blocklistInvalidJid => '請輸入有效的地址。';

  @override
  String get blocklistBlockedStatus => '已封鎖';

  @override
  String blocklistBlockFailed(Object address) {
    return '無法封鎖 $address。請稍後再試。';
  }

  @override
  String blocklistBlockMultipleFailed(Object count) {
    return '無法封鎖 $count 個地址。請稍後再試。';
  }

  @override
  String blocklistUnblockFailed(Object address) {
    return '無法解除封鎖 $address。請稍後再試。';
  }

  @override
  String blocklistBlocked(Object address) {
    return '已封鎖 $address。';
  }

  @override
  String blocklistBlockedMultiple(Object count) {
    return '已封鎖 $count 個地址。';
  }

  @override
  String blocklistUnblocked(Object address) {
    return '已解除封鎖 $address。';
  }

  @override
  String get blocklistChangeUnconfirmed => '無法確認變更。請在此帳戶重新連線後查看封鎖名單。';

  @override
  String get blocklistBlockingUnsupported => '伺服器不支援封鎖。';

  @override
  String get blocklistUnblockingUnsupported => '伺服器不支援解除封鎖。';

  @override
  String get blocklistUnblockAllFailed => '無法解除封鎖用戶。請稍後再試。';

  @override
  String get blocklistUnblockAllSuccess => '已解除全部封鎖。';

  @override
  String get mucChangeNickname => '更改暱稱';

  @override
  String mucChangeNicknameWithCurrent(Object current) {
    return '更改暱稱（目前：$current）';
  }

  @override
  String get mucLeaveRoom => '離開聊天室';

  @override
  String get mucLeaveRoomConfirmTitle => '離開聊天室？';

  @override
  String get mucLeaveRoomConfirmBody => '你將離開此聊天室，而它會在本機關閉，直到你再次加入。';

  @override
  String get mucDestroyRoom => '刪除聊天室';

  @override
  String get mucDestroyRoomConfirmTitle => '刪除聊天室？';

  @override
  String get mucDestroyRoomConfirmBody => '這會為所有成員移除此聊天室，包括目前離線的成員。';

  @override
  String get mucNoMembers => '暫無成員';

  @override
  String get mucInviteUsers => '邀請用戶';

  @override
  String get mucSendInvites => '發送邀請';

  @override
  String get mucInviteEligibleRecipientsOnly =>
      '只有你帳號所在網域上的一對一 XMPP 聯絡人才能被邀請加入聊天室。';

  @override
  String get mucChangeNicknameTitle => '更改暱稱';

  @override
  String get mucEnterNicknamePlaceholder => '輸入暱稱';

  @override
  String get mucUpdateNickname => '更新';

  @override
  String get mucMembersTitle => '成員';

  @override
  String get mucMemberListMayBeIncomplete => '此列表可能不完整。伺服器或你在聊天室中的角色可能會隱藏部分成員。';

  @override
  String get mucEditAvatar => '編輯聊天室頭像';

  @override
  String get mucAvatarMenuDescription => '聊天室成員會看到此頭像。';

  @override
  String get mucInviteUser => '邀請用戶';

  @override
  String get mucSectionOwners => '擁有者';

  @override
  String get mucSectionAdmins => '管理員';

  @override
  String get mucSectionModerators => '版主';

  @override
  String get mucSectionMembers => '成員';

  @override
  String get mucSectionParticipants => '參與者';

  @override
  String get mucSectionVisitors => '訪客';

  @override
  String get mucRoleOwner => '擁有者';

  @override
  String get mucRoleAdmin => '管理員';

  @override
  String get mucRoleMember => '成員';

  @override
  String get mucRoleParticipant => '參與者';

  @override
  String get mucRoleVisitor => '訪客';

  @override
  String get mucRoleModerator => '版主';

  @override
  String get mucActionOpenChat => '打開聊天';

  @override
  String get mucActionKick => '移出';

  @override
  String get mucActionBan => '封禁';

  @override
  String get mucActionMakeMember => '設為成員';

  @override
  String get mucActionMakeAdmin => '設為管理員';

  @override
  String get mucActionMakeOwner => '設為擁有者';

  @override
  String get mucActionGrantModerator => '授予版主';

  @override
  String get mucActionRevokeModerator => '取消版主';

  @override
  String get chatsEmptyList => '暫時沒有聊天';

  @override
  String chatsDeleteConfirmMessage(Object chatTitle) {
    return '從此裝置刪除 $chatTitle 及其訊息？當中的電郵亦會從郵箱刪除。其他裝置上的副本可能仍會保留。';
  }

  @override
  String get chatsDeleteMessagesOption => '同時刪除訊息';

  @override
  String get chatsDeleteSuccess => '聊天已刪除。';

  @override
  String get chatsExportNoContent => '沒有可匯出的文字內容';

  @override
  String get chatsExportShareText => '來自 Axichat 的聊天匯出';

  @override
  String chatsExportShareSubject(Object chatTitle) {
    return '與 $chatTitle 的聊天';
  }

  @override
  String get chatsExportSuccess => '聊天已匯出';

  @override
  String get chatsExportIncomplete => '匯出已儲存，但有警告';

  @override
  String get chatsExportIncompleteMessage =>
      '部分電子郵件內容或附件未包含在內；請查看 ZIP 中的 warnings.txt。';

  @override
  String get chatsExportFailure => '無法匯出聊天';

  @override
  String get chatExportWarningTitle => '匯出聊天記錄';

  @override
  String get chatExportWarningMessage => '聊天匯出未加密，可能會被其他應用程式或雲端服務讀取。';

  @override
  String get chatsArchivedRestored => '聊天已還原';

  @override
  String get chatsArchivedHint => '聊天已封存（設定 → 已封存聊天）';

  @override
  String get chatsVisibleNotice => '聊天已重新可見';

  @override
  String get chatsHiddenNotice => '聊天已隱藏（使用篩選顯示）';

  @override
  String chatsUnreadLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 則未讀訊息',
      zero: '沒有未讀訊息',
    );
    return '$_temp0';
  }

  @override
  String get chatsSemanticsUnselectHint => '點擊取消選取聊天';

  @override
  String get chatsSemanticsSelectHint => '點擊選取聊天';

  @override
  String get chatsSemanticsOpenHint => '點擊開啟聊天';

  @override
  String get chatsHideActions => '隱藏聊天操作';

  @override
  String get chatsShowActions => '顯示聊天操作';

  @override
  String get chatsSelectedLabel => '聊天已選取';

  @override
  String get chatsSelectLabel => '選取聊天';

  @override
  String get chatsExportFileLabel => '聊天';

  @override
  String get chatSelectionExportEmptyTitle => '沒有可匯出的訊息';

  @override
  String get chatSelectionExportEmptyMessage => '選擇包含文字內容的聊天';

  @override
  String get chatSelectionExportShareText => '來自 Axichat 的聊天匯出';

  @override
  String get chatSelectionExportShareSubject => 'Axichat 聊天匯出';

  @override
  String get chatSelectionExportReadyTitle => '匯出已儲存';

  @override
  String chatSelectionExportReadyMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已儲存 # 個聊天',
      one: '已儲存 # 個聊天',
    );
    return '$_temp0';
  }

  @override
  String get chatSelectionExportFailedTitle => '匯出失敗';

  @override
  String get chatSelectionExportFailedMessage => '無法匯出所選聊天';

  @override
  String get chatSelectionDeleteConfirmTitle => '刪除聊天？';

  @override
  String chatSelectionDeleteConfirmMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '從此裝置刪除 # 個聊天及其訊息？這亦會刪除郵箱中的電郵。其他裝置上的副本可能仍會保留。',
    );
    return '$_temp0';
  }

  @override
  String get chatsCreateGroupChatTooltip => '建立群組聊天';

  @override
  String get chatsCreateGroupSuccess => '群組聊天已建立。';

  @override
  String get chatsCreateGroupFailure => '無法建立群組聊天。';

  @override
  String get chatsCreateGroupAlreadyExists => '同名群組聊天已存在。';

  @override
  String get chatsRefreshFailed => '同步失敗。';

  @override
  String get chatsRoomLabel => '聊天室';

  @override
  String get chatsCreateChatRoomTitle => '建立聊天室';

  @override
  String get chatsCreateChatRoomAction => '建立聊天室';

  @override
  String get chatsRoomNamePlaceholder => '名稱';

  @override
  String chatsRoomAccountHint(String account) {
    return '此群組將使用 $account。連結帳戶無法建立群組。';
  }

  @override
  String get chatsRoomNameRequiredError => '聊天室名稱不能為空。';

  @override
  String chatsRoomNameInvalidCharacterError(Object character) {
    return '聊天室名稱不能包含$character。';
  }

  @override
  String get chatUnavailable => '此對話已無法使用。';

  @override
  String get chatsArchiveTitle => '封存';

  @override
  String get chatsArchiveEmpty => '暫無已封存的聊天';

  @override
  String calendarTileNow(Object title) {
    return '現在：$title';
  }

  @override
  String calendarTileNext(Object title) {
    return '下一個：$title';
  }

  @override
  String get calendarTileNone => '沒有即將進行的任務';

  @override
  String get calendarViewDayShort => '日';

  @override
  String get calendarViewWeekShort => '週';

  @override
  String get calendarViewMonthShort => '月';

  @override
  String get calendarShowCompleted => '顯示已完成';

  @override
  String get calendarHideCompleted => '隱藏已完成';

  @override
  String get rosterAddTooltip => '加入聯絡人';

  @override
  String get rosterAddLabel => '聯絡人';

  @override
  String get rosterAddTitle => '新增聯絡人';

  @override
  String rosterAddedToContacts(Object user) {
    return '已將$user加入聯絡人。';
  }

  @override
  String get rosterEmpty => '暫無聯絡人';

  @override
  String get rosterCompose => '撰寫';

  @override
  String rosterRemoveConfirm(Object jid) {
    return '將 $jid 從聯絡人移除？';
  }

  @override
  String get rosterInvitesEmpty => '暫無邀請';

  @override
  String rosterRejectInviteConfirm(Object jid) {
    return '拒絕來自 $jid 的邀請？';
  }

  @override
  String get rosterAddContactTooltip => '新增聯絡人';

  @override
  String get contactsDisplayNameLabel => '顯示名稱';

  @override
  String get contactsNewLabel => '新增';

  @override
  String get contactsLocalOnlyLabel => '僅在此裝置上';

  @override
  String get contactsNoLongerAvailable => '此聯絡人已無法使用。';

  @override
  String get contactsLoadFailed => '無法載入聯絡人。';

  @override
  String get contactsDetailsLoadFailed => '無法載入聯絡人詳細資料。';

  @override
  String get contactsDetailsSectionTitle => '詳細資料';

  @override
  String get contactsFolderRoutingDetailLabel => '屬於';

  @override
  String get contactsAddressLabel => '地址';

  @override
  String get contactsShowAll => '顯示所有聯絡人';

  @override
  String get contactsStoredLabel => '已儲存';

  @override
  String get contactsChatContactLabel => '聊天聯絡人';

  @override
  String get contactsEmailContactLabel => '電郵聯絡人';

  @override
  String get contactsMessagesLabel => '訊息';

  @override
  String get contactsEmailLabel => '電子郵件';

  @override
  String get contactsMessagesNameLabel => '訊息名稱';

  @override
  String get contactsEmailNameLabel => '電郵名稱';

  @override
  String get contactsGivenNameLabel => '名字';

  @override
  String get contactsAdditionalNameLabel => '中間名';

  @override
  String get contactsFamilyNameLabel => '姓氏';

  @override
  String get contactsPrefixLabel => '前綴';

  @override
  String get contactsSuffixLabel => '後綴';

  @override
  String get contactsNicknameLabel => '暱稱';

  @override
  String get contactsOrganizationLabel => '機構';

  @override
  String get contactsBirthdayLabel => '生日';

  @override
  String get contactsAnniversaryLabel => '紀念日';

  @override
  String get contactsEmailsLabel => '電郵地址';

  @override
  String get contactsXmppAddressesLabel => '聊天地址';

  @override
  String get contactsPhonesLabel => '電話號碼';

  @override
  String get contactsUrlsLabel => '網站';

  @override
  String get contactsPostalAddressesLabel => '地址';

  @override
  String get contactsNoteLabel => '備註';

  @override
  String get contactsOnePerLineHint => '每行一個';

  @override
  String get contactsDateValueHint => 'YYYY-MM-DD';

  @override
  String get contactsOpenChat => '打開聊天';

  @override
  String get contactsComposeEmail => '撰寫電郵';

  @override
  String get contactsEmailUnavailableLabel => '電子郵件目前無法使用。';

  @override
  String get contactsRemoveContactLabel => '移除聯絡人';

  @override
  String contactsRemoveContactConfirm(Object jid) {
    return '從聯絡人中移除 $jid？';
  }

  @override
  String get contactsRemoveXmppLabel => '移除聊天聯絡人';

  @override
  String get contactsRemoveEmailLabel => '移除電郵聯絡人';

  @override
  String contactsRemoveEmailConfirm(Object jid) {
    return '將 $jid 從電郵聯絡人中移除？';
  }

  @override
  String get jidInputPlaceholder => 'john@axi.im';

  @override
  String get jidInputInvalid => '請輸入有效的地址。';

  @override
  String get sessionCapabilityChat => '聊天';

  @override
  String get sessionCapabilityEmail => '電郵';

  @override
  String get sessionCapabilityStatusConnected => '已連線';

  @override
  String get sessionCapabilityStatusConnecting => '連線中';

  @override
  String get sessionCapabilityStatusError => '錯誤';

  @override
  String get sessionCapabilityStatusOffline => '離線';

  @override
  String get sessionCapabilityStatusOff => '關閉';

  @override
  String get sessionCapabilityStatusSyncing => '同步中';

  @override
  String get emailSyncMessageSyncing => '正在同步電郵...';

  @override
  String get emailSyncMessageConnecting => '正在連線到電郵伺服器...';

  @override
  String get emailSyncMessageDisconnected => '已與電郵伺服器中斷連線。';

  @override
  String get emailSyncMessageGroupMembershipChanged => '電郵群組成員已變更。請重新開啟聊天。';

  @override
  String get emailSyncMessageHistorySyncing => '正在同步電郵歷史...';

  @override
  String get emailSyncMessageRetrying => '電郵同步將很快重試...';

  @override
  String get emailSyncMessageRefreshing => '正在於中斷後更新電郵同步…';

  @override
  String get emailSyncMessageRefreshFailed => '無法更新電郵同步。請嘗試重新開啟應用程式。';

  @override
  String get authChangePasswordPending => '正在更新密碼...';

  @override
  String get authEndpointAdvancedHint => '進階選項';

  @override
  String get authEndpointApiPortPlaceholder => 'API 埠';

  @override
  String get authEndpointDescription => '為此帳戶設定 XMPP/SMTP 端點。';

  @override
  String get authEndpointDomainPlaceholder => '網域';

  @override
  String get authEndpointPortPlaceholder => '埠';

  @override
  String get authEndpointRequireDnssecLabel => '需要 DNSSEC';

  @override
  String get authEndpointReset => '重設';

  @override
  String get authEndpointSmtpHostPlaceholder => 'SMTP 主機';

  @override
  String get authEndpointSmtpLabel => 'SMTP';

  @override
  String get authEndpointTitle => '端點設定';

  @override
  String get authEndpointUseDnsLabel => '使用 DNS';

  @override
  String get authEndpointUseSrvLabel => '使用 SRV';

  @override
  String get authEndpointXmppHostPlaceholder => 'XMPP 主機';

  @override
  String get authEndpointXmppLabel => 'XMPP';

  @override
  String get authUnregisterPending => '正在取消註冊...';

  @override
  String calendarAddTaskError(Object details) {
    return '無法新增任務：$details';
  }

  @override
  String get calendarBackToCalendar => '返回日曆';

  @override
  String get calendarLoadingMessage => '正在載入日曆...';

  @override
  String get calendarCriticalPathAddTask => '新增任務';

  @override
  String get calendarCriticalPathAddToTitle => '加入關鍵路徑';

  @override
  String get calendarCriticalPathCreatePrompt => '建立關鍵路徑以開始';

  @override
  String get calendarCriticalPathDragHint => '拖曳任務以重新排序';

  @override
  String get calendarTaskDragShowcaseTitle => '拖曳任務';

  @override
  String get calendarTaskDragShowcaseDescription =>
      '將任務拖到網格可安排時間，拖到列表可移動或重新排序，拖到螢幕邊緣可切換頁面，拖到底部列可切換檢視。';

  @override
  String get calendarTaskDragHoldShowcaseTitle => '按住以拖曳';

  @override
  String get calendarTaskDragHoldShowcaseDescription => '按住任務即可開始拖曳。';

  @override
  String get calendarTaskDragGridDropTipTitle => '安排任務';

  @override
  String get calendarTaskDragGridDropTipDescription => '放到網格中即可安排任務時間。';

  @override
  String get calendarTaskDragListDropTipTitle => '移動任務';

  @override
  String get calendarTaskDragListDropTipDescription => '放到列表中即可移動或重新排序任務。';

  @override
  String get calendarTaskDragPageEdgeTipTitle => '切換頁面';

  @override
  String get calendarTaskDragPageEdgeTipDescription => '拖到網格邊緣即可切換頁面。';

  @override
  String get calendarTaskDragBottomBarTipTitle => '切換檢視';

  @override
  String get calendarTaskDragBottomBarTipDescription => '拖到底部列即可在日程和任務列表之間切換。';

  @override
  String get calendarCriticalPathEmptyTasks => '此路徑中暫時沒有任務';

  @override
  String get calendarCriticalPathNameEmptyError => '請輸入名稱';

  @override
  String get calendarCriticalPathNamePlaceholder => '關鍵路徑名稱';

  @override
  String get calendarCriticalPathNamePrompt => '名稱';

  @override
  String get calendarCriticalPathTaskOrderTitle => '排列任務';

  @override
  String get calendarCriticalPathsAll => '所有路徑';

  @override
  String get calendarCriticalPathsEmpty => '暫時沒有關鍵路徑';

  @override
  String get calendarCriticalPathsNew => '新增關鍵路徑';

  @override
  String get calendarCriticalPathRenameTitle => '重新命名關鍵路徑';

  @override
  String get calendarCriticalPathDeleteTitle => '刪除關鍵路徑';

  @override
  String get calendarCriticalPathsTitle => '關鍵路徑';

  @override
  String get calendarCriticalPathShareAction => '分享至聊天';

  @override
  String get calendarCriticalPathShareTitle => '分享關鍵路徑';

  @override
  String get calendarCriticalPathShareSubtitle => '將關鍵路徑發送到聊天。';

  @override
  String get calendarCriticalPathShareTargetLabel => '分享給';

  @override
  String get calendarCriticalPathShareButtonLabel => '分享';

  @override
  String get calendarCriticalPathShareMissingChats => '沒有可用的聊天。';

  @override
  String get calendarCriticalPathShareMissingRecipient => '請選擇要分享的聊天。';

  @override
  String get calendarCriticalPathShareMissingService => '日曆分享不可用。';

  @override
  String get calendarCriticalPathShareFailed => '分享關鍵路徑失敗。';

  @override
  String get calendarCriticalPathShareRequiresTwoTasks => '關鍵路徑至少需要兩個可用工作才能分享。';

  @override
  String get calendarCriticalPathShareSuccess => '關鍵路徑已分享。';

  @override
  String calendarCriticalPathProgressSummary(int completed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '已按順序完成$completed/$total項任務',
      one: '已按順序完成$completed/$total項任務',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathProgressHint => '按清單順序完成任務以推進進度。';

  @override
  String get calendarCriticalPathProgressLabel => '進度';

  @override
  String calendarCriticalPathProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String get calendarCriticalPathFocus => '聚焦';

  @override
  String get calendarCriticalPathUnfocus => '取消聚焦';

  @override
  String calendarCriticalPathFocusedNotice(Object name) {
    return '「$name」已聚焦。';
  }

  @override
  String get calendarCriticalPathCompletedLabel => '已完成';

  @override
  String calendarCriticalPathQueuedAdd(Object name) {
    return '儲存時將新增到「$name」';
  }

  @override
  String calendarCriticalPathQueuedCreate(Object name) {
    return '已建立「$name」並加入佇列';
  }

  @override
  String get calendarCriticalPathUnavailable => '此檢視中無法使用關鍵路徑。';

  @override
  String get calendarCriticalPathAddAfterSaveFailed => '任務已儲存，但無法新增到關鍵路徑。';

  @override
  String calendarCriticalPathAddSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已將$count個任務新增到「$name」。',
      one: '已新增到「$name」。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathCreateSuccess(int count, Object name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已建立「$name」並新增$count個任務。',
      one: '已建立「$name」並新增任務。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAddFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '無法將這些任務新增到關鍵路徑。',
      one: '無法將任務新增到關鍵路徑。',
    );
    return '$_temp0';
  }

  @override
  String calendarCriticalPathAlreadyContainsTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '任務已在此關鍵路徑中。',
      one: '任務已在此關鍵路徑中。',
    );
    return '$_temp0';
  }

  @override
  String get calendarCriticalPathCreateFailed => '無法建立關鍵路徑。';

  @override
  String get calendarTaskSearchTitle => '搜尋任務';

  @override
  String calendarTaskSearchAddToTitle(Object name) {
    return '加入到$name';
  }

  @override
  String get calendarTaskSearchSubtitle => '搜尋標題、描述、地點、分類、優先級與截止日期。';

  @override
  String get calendarTaskSearchAddToSubtitle => '點按任務以將其加入關鍵路徑順序。';

  @override
  String get calendarTaskSearchHint =>
      'title:, desc:, location:, category:work, priority:urgent, status:done';

  @override
  String get calendarTaskSearchEmptyPrompt => '開始輸入以搜尋任務';

  @override
  String get calendarTaskSearchEmptyNoResults => '沒有相符的工作';

  @override
  String get calendarTaskSearchEmptyHint =>
      '使用過濾條件，如 title:, desc:, location:, priority:critical, status:done, deadline:today.';

  @override
  String get calendarTaskSearchFilterScheduled => '已安排';

  @override
  String get calendarTaskSearchFilterUnscheduled => '未安排';

  @override
  String get calendarTaskSearchFilterReminders => '提醒';

  @override
  String get calendarTaskSearchFilterOpen => '未完成';

  @override
  String get calendarTaskSearchFilterCompleted => '已完成';

  @override
  String calendarTaskSearchDueDate(Object date) {
    return '到期 $date';
  }

  @override
  String calendarTaskSearchOverdueDate(Object date) {
    return '逾期 · $date';
  }

  @override
  String calendarDeleteTaskConfirm(Object title) {
    return '刪除「$title」？';
  }

  @override
  String get calendarErrorTitleEmptyFriendly => '標題不能為空';

  @override
  String get calendarExportFormatIcsSubtitle => '供日曆用戶端使用';

  @override
  String get calendarExportFormatIcsTitle => '匯出 .ics';

  @override
  String calendarRemovePathConfirm(Object name) {
    return '要將此任務從「$name」移除？';
  }

  @override
  String get calendarSandboxHint => '先在此規劃任務，再分配到路徑。';

  @override
  String get chatAlertHide => '隱藏';

  @override
  String get chatAlertIgnore => '忽略';

  @override
  String get chatAttachmentTapToLoad => '點擊載入';

  @override
  String chatMessageAddRecipientSuccess(Object recipient) {
    return '已新增 $recipient';
  }

  @override
  String get chatMessageAddRecipients => '新增收件人';

  @override
  String get chatMessageCreateChat => '建立聊天';

  @override
  String chatMessageCreateChatFailure(Object reason) {
    return '無法建立聊天：$reason';
  }

  @override
  String get chatMessageInfoDevice => '裝置';

  @override
  String get chatMessageInfoError => '錯誤';

  @override
  String get chatMessageInfoProtocol => '通訊協定';

  @override
  String get chatMessageInfoTimestamp => '時間戳記';

  @override
  String get chatMessageOpenChat => '開啟聊天';

  @override
  String get chatMessageStatusDisplayed => '已讀';

  @override
  String get chatMessageStatusReceived => '已接收';

  @override
  String get chatMessageStatusSent => '已傳送';

  @override
  String get commonActions => '操作';

  @override
  String get commonNext => '下一步';

  @override
  String get commonPrevious => '上一步';

  @override
  String emailDemoAccountLabel(Object account) {
    return '帳號：$account';
  }

  @override
  String get emailDemoDefaultMessage => '來自 Axichat 的問候';

  @override
  String get emailDemoDisplayNameSelf => '自己';

  @override
  String get emailDemoErrorMissingPassphrase => '缺少資料庫密碼短語。';

  @override
  String get emailDemoErrorMissingPrefix => '缺少資料庫前綴。';

  @override
  String get emailDemoErrorMissingProfile => '找不到主要個人檔案。請先登入。';

  @override
  String get emailDemoMessageLabel => '示範訊息';

  @override
  String get emailDemoProvisionButton => '設定電郵';

  @override
  String get emailDemoSendButton => '傳送示範訊息';

  @override
  String get emailDemoStatusIdle => '閒置';

  @override
  String emailDemoStatusLabel(Object status) {
    return '狀態：$status';
  }

  @override
  String get emailDemoStatusLoginToProvision => '請先登入以設定電郵。';

  @override
  String get emailDemoStatusNotProvisioned => '未設定';

  @override
  String emailDemoStatusProvisionFailed(Object error) {
    return '設定失敗：$error';
  }

  @override
  String get emailDemoStatusProvisionFirst => '請先設定一個帳號。';

  @override
  String emailDemoStatusProvisioned(Object address) {
    return '已設定 $address';
  }

  @override
  String get emailDemoStatusProvisioning => '正在設定電郵帳號…';

  @override
  String get emailDemoStatusReady => '就緒';

  @override
  String emailDemoStatusSendFailed(Object error) {
    return '傳送失敗：$error';
  }

  @override
  String get emailDemoStatusSending => '正在傳送示範訊息…';

  @override
  String emailDemoStatusSent(Object id) {
    return '示範訊息已傳送（id=$id）';
  }

  @override
  String get emailDemoTitle => '電郵傳輸示範';

  @override
  String get verificationAddLabelPlaceholder => '新增標籤';

  @override
  String get verificationFingerprintChanged => '此裝置的金鑰已變更。請先檢查新指紋，再進行驗證。';

  @override
  String get verificationFailed => '無法更新加密設定。請重試。';

  @override
  String get verificationCurrentDevice => '目前裝置';

  @override
  String verificationDeviceIdLabel(Object id) {
    return 'ID：$id';
  }

  @override
  String get verificationNotTrusted => '不受信任';

  @override
  String get verificationRegenerateDevice => '重新產生裝置';

  @override
  String get verificationRegenerateWarning => '只在你是進階使用者時才這樣做。';

  @override
  String get verificationTrustBlind => '盲目信任';

  @override
  String get verificationTrustNone => '不信任';

  @override
  String get verificationTrustVerified => '已驗證';

  @override
  String get verificationTrusted => '受信任';

  @override
  String get avatarSavedMessage => '頭像已儲存。';

  @override
  String get avatarOpenError => '無法開啟該檔案。';

  @override
  String get avatarReadError => '無法讀取該檔案。';

  @override
  String get avatarInvalidImageError => '該檔案不是有效的影像。';

  @override
  String get avatarProcessError => '無法處理該影像。';

  @override
  String get avatarTemplateLoadError => '無法載入該頭像選項。';

  @override
  String get avatarMissingDraftError => '請先選擇或建立頭像。';

  @override
  String get avatarXmppDisconnectedError => '儲存頭像前請先連線到 XMPP。';

  @override
  String get avatarPublishRejectedError => '你的伺服器拒絕了頭像發佈。';

  @override
  String get avatarPublishTimeoutError => '頭像上傳逾時。請再試一次。';

  @override
  String get avatarPublishGenericError => '無法發佈頭像。請檢查連線後再試一次。';

  @override
  String get avatarPublishUnexpectedError => '上傳頭像時發生意外錯誤。';

  @override
  String get avatarCropTitle => '裁剪與聚焦';

  @override
  String get avatarCropDescription =>
      '拖曳或調整方框大小以設定裁剪範圍。重設到中央並依照圓形，讓它與已儲存的頭像一致。';

  @override
  String get avatarCropPlaceholder => '加入相片或選擇預設頭像以調整構圖。';

  @override
  String avatarCropSizeLabel(Object pixels) {
    return '$pixels 像素裁剪';
  }

  @override
  String get avatarCropSavedSize => '已儲存為 256×256 • < 64 KB';

  @override
  String get avatarBackgroundTitle => '背景顏色';

  @override
  String get avatarBackgroundDescription => '儲存前可使用色輪或預設為透明頭像著色。';

  @override
  String get avatarBackgroundWheelTitle => '色輪與十六進位';

  @override
  String get avatarBackgroundWheelDescription => '拖曳色輪或輸入十六進位值。';

  @override
  String get avatarBackgroundTransparent => '透明';

  @override
  String get avatarBackgroundPreview => '預覽已儲存的圓形著色效果。';

  @override
  String get avatarDefaultsTitle => '預設頭像';

  @override
  String get avatarCategoryAbstract => '抽象';

  @override
  String get avatarCategoryStem => 'STEM';

  @override
  String get avatarCategorySports => '體育';

  @override
  String get avatarCategoryMusic => '音樂';

  @override
  String get avatarCategoryMisc => '興趣與遊戲';

  @override
  String avatarTemplateAbstract(Object index) {
    return '抽象 $index';
  }

  @override
  String get avatarTemplateAtom => '原子';

  @override
  String get avatarTemplateBeaker => '燒杯';

  @override
  String get avatarTemplateCompass => '指南針';

  @override
  String get avatarTemplateCpu => 'CPU';

  @override
  String get avatarTemplateGear => '齒輪';

  @override
  String get avatarTemplateGlobe => '地球';

  @override
  String get avatarTemplateLaptop => '手提電腦';

  @override
  String get avatarTemplateMicroscope => '顯微鏡';

  @override
  String get avatarTemplateRobot => '機械人';

  @override
  String get avatarTemplateStethoscope => '聽診器';

  @override
  String get avatarTemplateTelescope => '望遠鏡';

  @override
  String get avatarTemplateArchery => '射箭';

  @override
  String get avatarTemplateBaseball => '棒球';

  @override
  String get avatarTemplateBasketball => '籃球';

  @override
  String get avatarTemplateBoxing => '拳擊';

  @override
  String get avatarTemplateCycling => '單車';

  @override
  String get avatarTemplateDarts => '飛鏢';

  @override
  String get avatarTemplateFootball => '美式足球';

  @override
  String get avatarTemplateGolf => '高爾夫';

  @override
  String get avatarTemplatePingPong => '乒乓球';

  @override
  String get avatarTemplateSkiing => '滑雪';

  @override
  String get avatarTemplateSoccer => '足球';

  @override
  String get avatarTemplateTennis => '網球';

  @override
  String get avatarTemplateVolleyball => '排球';

  @override
  String get avatarTemplateDrums => '鼓';

  @override
  String get avatarTemplateElectricGuitar => '電吉他';

  @override
  String get avatarTemplateGuitar => '吉他';

  @override
  String get avatarTemplateMicrophone => '麥克風';

  @override
  String get avatarTemplatePiano => '鋼琴';

  @override
  String get avatarTemplateSaxophone => '薩克斯風';

  @override
  String get avatarTemplateViolin => '小提琴';

  @override
  String get avatarTemplateCards => '紙牌';

  @override
  String get avatarTemplateChess => '國際象棋';

  @override
  String get avatarTemplateChessAlt => '國際象棋（替代）';

  @override
  String get avatarTemplateDice => '骰子';

  @override
  String get avatarTemplateDiceAlt => '骰子（替代）';

  @override
  String get avatarTemplateEsports => '電競';

  @override
  String get avatarTemplateSword => '劍';

  @override
  String get avatarTemplateVideoGames => '電子遊戲';

  @override
  String get avatarTemplateVideoGamesAlt => '電子遊戲（替代）';

  @override
  String get commonDone => '完成';

  @override
  String get commonRename => '重新命名';

  @override
  String get calendarHour => '小時';

  @override
  String get calendarMinute => '分鐘';

  @override
  String get calendarPasteTaskHere => '在此貼上任務';

  @override
  String get calendarQuickAddTask => '快速新增任務';

  @override
  String get calendarSplitTaskAt => '拆分任務於';

  @override
  String get calendarAddDayEvent => '新增日程事件';

  @override
  String get calendarZoomOut => '縮小 (Ctrl/Cmd + -)';

  @override
  String get calendarZoomIn => '放大 (Ctrl/Cmd + +)';

  @override
  String get calendarChecklistItem => '清單項目';

  @override
  String get calendarRemoveItem => '移除項目';

  @override
  String get calendarChecklistAddHint => '新增項目';

  @override
  String get calendarAddChecklistItem => '新增清單項目';

  @override
  String get calendarRepeatTimes => '重複次數';

  @override
  String get calendarDayEventHint => '生日、節日或備註';

  @override
  String get calendarOptionalDetails => '可選詳情';

  @override
  String get calendarDates => '日期';

  @override
  String get calendarTaskEntryHint => '需要做甚麼？';

  @override
  String get calendarDescriptionLabel => '描述';

  @override
  String get calendarLocationLabel => '位置';

  @override
  String get calendarSetDeadline => '設定截止時間';

  @override
  String get calendarTaskTitleHint => '任務標題';

  @override
  String get calendarDescriptionOptionalHint => '描述（可選）';

  @override
  String get calendarLocationOptionalHint => '地點（可選）';

  @override
  String get calendarCloseTooltip => '關閉';

  @override
  String get calendarBranch => '分支';

  @override
  String get calendarPickDifferentTask => '為此時段選擇其他任務';

  @override
  String get calendarSyncRequest => '請求';

  @override
  String get calendarSyncPush => '推送';

  @override
  String get calendarImportant => '重要';

  @override
  String get calendarUrgent => '緊急';

  @override
  String get calendarClearSchedule => '清除日程';

  @override
  String get calendarEditTaskTooltip => '編輯任務';

  @override
  String get calendarDeleteTaskTooltip => '刪除任務';

  @override
  String get calendarBackToChats => '返回聊天';

  @override
  String get calendarBackToLogin => '返回登入';

  @override
  String get calendarRemindersSection => '提醒';

  @override
  String get settingsAutoLoadEmailImages => '自動載入電郵圖片';

  @override
  String get settingsAutoLoadEmailImagesDescription => '可能會向寄件人洩露您的IP地址';

  @override
  String get settingsAutoDownloadImages => '自動下載圖片';

  @override
  String get settingsAutoDownloadImagesDescription => '當此聊天允許自動下載時適用。';

  @override
  String get settingsAutoDownloadVideos => '自動下載影片';

  @override
  String get settingsAutoDownloadVideosDescription => '當此聊天允許自動下載時適用。';

  @override
  String get settingsAutoDownloadDocuments => '自動下載文件';

  @override
  String get settingsAutoDownloadDocumentsDescription => '當此聊天允許自動下載時適用。';

  @override
  String get settingsAutoDownloadArchives => '自動下載壓縮檔';

  @override
  String get settingsAutoDownloadArchivesDescription => '當此聊天允許自動下載時適用。';

  @override
  String get settingsAutoDownloadScopeAlways => '始終';

  @override
  String get settingsAutoDownloadScopeTrustedContacts => '僅限受信任聯絡人。';

  @override
  String get emailEncryptionBetaLabel => '電郵加密';

  @override
  String get emailEncryptionBetaChip => '實驗性';

  @override
  String emailEncryptionBetaEnabledStatus(Object address) {
    return '已為 $address 開啟';
  }

  @override
  String emailEncryptionBetaDisabledStatus(Object address) {
    return '已為 $address 關閉';
  }

  @override
  String emailEncryptionBetaDisabledExistingKeyStatus(Object address) {
    return '已為 $address 關閉；此裝置上已有金鑰';
  }

  @override
  String get emailEncryptionBetaEnableAction => '開啟';

  @override
  String get emailEncryptionBetaDisableAction => '關閉';

  @override
  String get emailEncryptionBetaWarningTitle => '電郵加密';

  @override
  String get emailEncryptionBetaWarningBody =>
      '只有在你了解 OpenPGP 金鑰時才開啟此功能。這是一次性的金鑰設定：如果此裝置尚未有電郵加密金鑰，接下來匯入或建立的金鑰會成為此電郵帳戶的本機自用金鑰。請把這視為你為此帳戶匯入自己私密金鑰的唯一機會；一旦自用金鑰存在，Axichat 就會使用該金鑰，並且不會在這裡提供替換。此測試版可能會令電郵使用較不方便：加密是機會式的，並非每封外寄電郵都會加密，而且加密電郵較難在多部裝置上使用。每部裝置都必須手動匯入同一個私密金鑰，否則可能無法讀取加密訊息。此設定只影響電郵傳送。一般聊天/XMPP 傳送不會使用此 OpenPGP 電郵加密，除非你從傳送按鈕的長按選單中選擇以電郵傳送，或在該聊天的設定中開啟電郵傳送。如果你想要一般電郵體驗，請保持關閉。';

  @override
  String get emailEncryptionBetaExistingKeyWarningBody =>
      '此裝置已為此帳戶擁有 OpenPGP 電郵金鑰。開啟後將使用這個現有金鑰；Axichat 不會在這裡提供匯入或替換。你稍後可以為未來傳送關閉測試版，但這不會刪除或更改金鑰。此設定只影響電郵傳送。一般聊天/XMPP 傳送不會使用此 OpenPGP 電郵加密，除非你從傳送按鈕的長按選單中選擇以電郵傳送，或在該聊天的設定中開啟電郵傳送。';

  @override
  String get emailEncryptionBetaChooseActionTitle => '選擇金鑰設定';

  @override
  String get emailEncryptionBetaChooseActionBody =>
      '這是你為此帳戶匯入自己私密金鑰的唯一機會。請立即匯入未加密的 ASCII-armored OpenPGP 私密金鑰，或建立新金鑰並儲存匯出的壓縮檔。';

  @override
  String get emailEncryptionBetaImportAction => '匯入金鑰';

  @override
  String get emailEncryptionBetaCreateAction => '建立金鑰';

  @override
  String get emailEncryptionBetaExportFilename =>
      'axichat-email-openpgp-key.zip';

  @override
  String get emailEncryptionBetaUnsupportedFormat =>
      '請使用未加密的 ASCII-armored OpenPGP 私密金鑰。此測試版不支援受密碼短語保護的金鑰和二進制 .gpg 金鑰。';

  @override
  String get emailEncryptionBetaAmbiguousArchive =>
      '該壓縮檔包含多個可能的私密金鑰。匯出的壓縮檔必須剛好包含一個預設私密金鑰。';

  @override
  String get emailEncryptionBetaNoPrivateKeyFound =>
      '找不到 ASCII-armored OpenPGP 私密金鑰。';

  @override
  String get emailEncryptionBetaImportFailed => '金鑰匯入失敗。此測試版不支援受密碼短語保護的金鑰。';

  @override
  String get emailEncryptionBetaExportFailed => '金鑰匯出失敗。';

  @override
  String get emailEncryptionBetaSaveFailed => '金鑰壓縮檔未儲存。';

  @override
  String get emailEncryptionBetaNoActiveAccount => '請先設定電郵，再開啟電郵加密測試版。';

  @override
  String get emailEncryptionBetaActivationSuccess => '此裝置已開啟電郵加密測試版。';

  @override
  String get emailEncryptionBetaDisableSuccess => '未來新傳送將關閉電郵加密測試版。';

  @override
  String get emailEncryptionKeyIdentityWarningTitle => '確認金鑰身份';

  @override
  String emailEncryptionKeyIdentityWarningBody(
    Object fingerprint,
    Object identities,
  ) {
    return '此私密金鑰未列出目前電郵地址。指紋：$fingerprint。身份：$identities。只有在你確認此金鑰屬於目前帳戶後才繼續。';
  }

  @override
  String get emailEncryptionKeyIdentityNoIdentities => '金鑰中沒有身份';

  @override
  String get contactEmailEncryptionTitle => '電郵加密金鑰';

  @override
  String get contactEmailEncryptionActive => '有效';

  @override
  String get contactEmailEncryptionInactiveBetaOff => '已儲存';

  @override
  String get contactEmailEncryptionNoKey =>
      '新增聯絡人的公開金鑰，以便在你的電郵加密測試版開啟時加密未來新電郵。';

  @override
  String get contactEmailEncryptionNoActiveAccount => '請先設定電郵，再新增聯絡人公開金鑰。';

  @override
  String get contactEmailEncryptionAddPublicKey => '新增公開金鑰';

  @override
  String get contactEmailEncryptionReplacePublicKey => '取代公開金鑰';

  @override
  String get contactEmailEncryptionRemovePublicKey => '移除金鑰';

  @override
  String contactEmailEncryptionRemoveConfirm(Object address) {
    return '移除為 $address 儲存的公開金鑰？未來新電郵將使用一般 Autocrypt 行為。';
  }

  @override
  String contactEmailEncryptionFingerprint(Object fingerprint) {
    return '指紋：$fingerprint';
  }

  @override
  String get contactEmailEncryptionIdentityWarningTitle => '確認聯絡人金鑰';

  @override
  String contactEmailEncryptionIdentityWarningBody(
    Object address,
    Object fingerprint,
    Object identities,
  ) {
    return '此公開金鑰未列出 $address。指紋：$fingerprint。身份：$identities。只有在你確認此金鑰屬於該聯絡人後才繼續。';
  }

  @override
  String get contactEmailEncryptionImportSuccess => '聯絡人公開金鑰已儲存。';

  @override
  String get contactEmailEncryptionRemoveSuccess => '聯絡人公開金鑰已移除。';

  @override
  String get contactEmailEncryptionUnsupportedFormat =>
      '請使用一個未加密的 ASCII-armored OpenPGP 公開金鑰檔案。';

  @override
  String get contactEmailEncryptionImportFailed => '聯絡人公開金鑰匯入失敗。';

  @override
  String get contactEmailEncryptionRemoveFailed => '聯絡人公開金鑰移除失敗。';

  @override
  String get emailContactsImportTitle => '匯入聯絡人';

  @override
  String get historyCorrectAccountAddress => '更正地址並重新登入。現有對話會保留在原有帳戶內。';

  @override
  String get historyEmailWindow => '收件箱分批檢查，已傳送電郵按相同時段檢查。';

  @override
  String get historyImportPaused => '匯入已暫停。';

  @override
  String get historyChooseSentFolder =>
      '請選擇此帳戶儲存已傳送郵件的資料夾。Axichat 只在一個資料夾中搜尋已傳送郵件，稍後可更改。';

  @override
  String get historyIndexingSent => '正在檢查已寄出電郵的日期';

  @override
  String get historyImportingSent => '正在匯入已寄出電郵';

  @override
  String get historyWindowComplete => '此時段已處理完畢';

  @override
  String historyInboxCount(int n, int limit) {
    return '收件箱已檢查 $n 封，上限 $limit 封';
  }

  @override
  String historySentCount(int n, int total) {
    return '已寄出電郵已檢查 $n 封，共 $total 封';
  }

  @override
  String historySentSince(String date) {
    return '自 $date 起的寄件記錄';
  }

  @override
  String historyAddedCount(int n) {
    return '已匯入 $n 則訊息';
  }

  @override
  String historyUnplacedCount(int n) {
    return '已略過 $n 封電郵';
  }

  @override
  String get historyImportTitle => '匯入訊息記錄';

  @override
  String get historyImportDescription => '選擇帳戶及要檢查的舊項目數量，從最近可用的項目開始。';

  @override
  String get historyImportLimit => '每次匯入的訊息數目';

  @override
  String get historyImportUnavailable => '帳戶無法使用';

  @override
  String get historyImportQueued => '等候開始';

  @override
  String get historyImportChecking => '正在檢查伺服器';

  @override
  String get historyImportSaving => '正在將訊息儲存至此裝置';

  @override
  String get historyImportMore => '還有更早的記錄';

  @override
  String get historyImportEmpty => '找不到更早的項目';

  @override
  String get historyImportExhausted => '已到達封存記錄的開頭';

  @override
  String get historyImportFailed => '匯入中斷。你可以從上次儲存的頁面重試。';

  @override
  String historyImportCounts(int checked, int limit, int added) {
    return '已檢查 $checked 項（最多 $limit 項）· 已加入 $added 項';
  }

  @override
  String get emailHistoryImportTitle => '匯入電郵歷史';

  @override
  String get emailHistoryImportBannerBody =>
      '如果這個郵箱已有電郵，請將它們匯入到此裝置。匯入完成前請保持應用程式開啟。大型郵箱可能需要一段時間。';

  @override
  String get emailHistoryImportBannerAction => '匯入';

  @override
  String get emailHistoryImportBannerRetry => '重試';

  @override
  String get emailHistoryImportBannerDismiss => '暫不';

  @override
  String get emailHistoryImportCompletedTitle => '電郵歷史檢查完成';

  @override
  String emailHistoryImportCompletedBody(String location) {
    return 'Axichat 已完成舊電郵檢查，並加入了可用電郵。如果你仍覺得缺少電郵，可以在「$location」中再次執行。';
  }

  @override
  String get emailHistoryImportFailedTitle => '電郵匯入未完成';

  @override
  String get emailHistoryImportFailedBody => '匯入無法完成。請檢查連線，保持應用程式開啟，然後重試。';

  @override
  String get emailHistoryImportStartedMessage => '電郵歷史匯入已開始。';

  @override
  String get emailHistoryImportFailedMessage => '無法開始匯入電郵歷史。';

  @override
  String get emailContactsImportSubtitle =>
      'Gmail、Outlook、Yahoo 的 CSV 或 vCard。';

  @override
  String get emailContactsImportFileAccessError => '無法存取所選檔案。';

  @override
  String get emailContactsImportAction => '匯入';

  @override
  String get emailContactsImportFormatLabel => '格式';

  @override
  String get emailContactsImportFileLabel => '檔案';

  @override
  String get emailContactsImportNoFile => '未選擇檔案';

  @override
  String get emailContactsImportChooseFile => '選擇檔案';

  @override
  String get emailContactsImportFormatGmail => 'Gmail CSV';

  @override
  String get emailContactsImportFormatOutlook => 'Outlook CSV';

  @override
  String get emailContactsImportFormatYahoo => 'Yahoo CSV';

  @override
  String get emailContactsImportFormatGenericCsv => '通用 CSV';

  @override
  String get emailContactsImportFormatVcard => 'vCard (VCF)';

  @override
  String get emailContactsImportNoValidContacts => '找不到有效聯絡人。';

  @override
  String get emailContactsImportAccountRequired => '請先設定電郵，再匯入聯絡人。';

  @override
  String get emailContactsImportEmptyFile => '所選檔案為空。';

  @override
  String get emailContactsImportReadFailure => '無法讀取該檔案。';

  @override
  String get emailContactsImportFileTooLarge => '此檔案過大，無法匯入。';

  @override
  String get emailContactsImportUnsupportedFile => '不支援的檔案類型。';

  @override
  String get emailContactsImportNoContacts => '該檔案中找不到聯絡人。';

  @override
  String get emailContactsImportTooManyContacts => '此檔案包含太多聯絡人，無法匯入。';

  @override
  String get emailContactsImportFailed => '匯入失敗。';

  @override
  String emailContactsImportSuccess(
    Object imported,
    Object duplicates,
    Object invalid,
    Object failed,
  ) {
    return '已匯入 $imported 個聯絡人。重複 $duplicates 個、無效 $invalid 個、失敗 $failed 個。';
  }

  @override
  String get fanOutErrorNoRecipients => '請至少選擇一位收件人。';

  @override
  String get fanOutErrorResolveFailed => '無法解析收件人。';

  @override
  String fanOutErrorTooManyRecipients(int max) {
    return '收件人過多（最多 $max 位）。';
  }

  @override
  String get fanOutErrorEmptyMessage => '傳送前請加入訊息或附件。';

  @override
  String get emailForwardingGuideTitle => '轉寄現有郵件';

  @override
  String get emailForwardingGuideSubtitle => '從 Gmail、Outlook 或任何服務供應商轉寄郵件。';

  @override
  String get emailForwardingWelcomeTitle => '歡迎使用 Axichat';

  @override
  String get emailForwardingGuideIntro =>
      '在 Axichat 地址接收轉寄的郵件。轉寄不會同步原有郵箱，亦不能使用原有地址寄件。';

  @override
  String get emailForwardingGuideLinkExistingEmailTitle => '設定郵件轉寄';

  @override
  String get emailForwardingGuideAddressHint => '在你的服務供應商轉寄設定中輸入此地址。';

  @override
  String get emailForwardingGuideAddressFallback => '你的 Axichat 地址會顯示在這裡。';

  @override
  String get emailForwardingGuideLinksTitle =>
      '此操作需要在你現有的電郵用戶端中完成。你的服務供應商應提供指引。如果你使用 Gmail 或 Outlook，以下是它們的指南：';

  @override
  String get emailForwardingGuideLinksSubtitle => '請在你的服務供應商說明文件中查找，或從這裡開始：';

  @override
  String get emailForwardingWelcomeSetupFrom => '設定轉寄來源：';

  @override
  String get emailForwardingWelcomeOtherProviderHint =>
      '如果你使用其他服務供應商，他們的網站也應該提供相關說明。';

  @override
  String get emailForwardingGuideNotificationsTitle => '訊息通知';

  @override
  String get emailForwardingGuideSettingsHint => '稍後可在設定中完成。';

  @override
  String get emailForwardingGuideSkipLabel => '暫時略過';

  @override
  String get emailForwardingProviderGmail => 'Gmail';

  @override
  String get emailForwardingProviderOutlook => 'Outlook';

  @override
  String get chatChooseTextToAdd => '選擇要新增的文字';

  @override
  String get notificationChannelMessages => '訊息';

  @override
  String get notificationNewMessageTitle => '新訊息';

  @override
  String get notificationNewEmailTitle => '新電郵';

  @override
  String get notificationOpenAction => '開啟通知';

  @override
  String get notificationAttachmentLabel => '附件';

  @override
  String notificationAttachmentLabelWithName(String filename) {
    return '附件：$filename';
  }

  @override
  String get notificationReactionFallback => '新反應';

  @override
  String notificationReactionLabel(String reaction) {
    return '反應：$reaction';
  }

  @override
  String get notificationWebxdcFallback => '新更新';

  @override
  String get notificationBackgroundConnectionDisabledTitle => '背景連線已停用';

  @override
  String get notificationBackgroundConnectionDisabledBody =>
      'Android 阻止了 Axichat 的訊息服務。請重新啟用覆蓋層和電池最佳化權限以恢復背景訊息。';

  @override
  String get calendarReminderDeadlineNow => '立即到期';

  @override
  String calendarReminderDueIn(Object duration) {
    return '$duration後到期';
  }

  @override
  String get calendarReminderStartingNow => '現在開始';

  @override
  String calendarReminderStartsIn(Object duration) {
    return '$duration後開始';
  }

  @override
  String get calendarReminderHappeningToday => '今天進行';

  @override
  String calendarReminderIn(Object duration) {
    return '$duration後';
  }

  @override
  String calendarReminderDurationDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天',
      one: '$count 天',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小時',
      one: '$count 小時',
    );
    return '$_temp0';
  }

  @override
  String calendarReminderDurationMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分鐘',
      one: '$count 分鐘',
    );
    return '$_temp0';
  }

  @override
  String get calendarExportCalendar => '匯出日曆';

  @override
  String get calendarBackupCalendar => '備份日曆';

  @override
  String get calendarImportCalendar => '匯入日曆';

  @override
  String get calendarSyncStatusSyncing => '同步中...';

  @override
  String get calendarSyncStatusFailed => '同步失敗';

  @override
  String get calendarSyncStatusSynced => '已同步';

  @override
  String get calendarSyncStatusIdle => '尚未同步';

  @override
  String calendarSplitTaskAtTime(Object time) {
    return '於 $time 拆分任務';
  }

  @override
  String get calendarSplitSelectTime => '選擇拆分時間';

  @override
  String get calendarTaskMarkIncomplete => '標記為未完成';

  @override
  String get calendarTaskCompleteAction => '完成';

  @override
  String get calendarTaskMarkComplete => '標記為完成';

  @override
  String get calendarTaskRemoveImportant => '移除重要標記';

  @override
  String get calendarTaskMarkImportant => '標記為重要';

  @override
  String get calendarTaskRemoveUrgent => '移除緊急標記';

  @override
  String get calendarTaskMarkUrgent => '標記為緊急';

  @override
  String get calendarDeselectTask => '取消選取任務';

  @override
  String get calendarAddTaskToSelection => '將任務加入選取';

  @override
  String get calendarSelectTask => '選取任務';

  @override
  String get calendarDeselectAllRepeats => '取消選取所有重複項';

  @override
  String get calendarAddAllRepeats => '加入所有重複項';

  @override
  String get calendarSelectAllRepeats => '選取所有重複項';

  @override
  String get calendarAddToSelection => '加入選取';

  @override
  String get calendarSelectAllTasks => '選取所有任務';

  @override
  String get calendarExitSelectionMode => '離開選取模式';

  @override
  String get calendarSplitTask => '拆分任務';

  @override
  String get calendarCopyTemplate => '複製範本';

  @override
  String calendarTaskAddedMessage(Object title) {
    return '已新增任務「$title」';
  }

  @override
  String calendarTasksAddedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 個任務已新增',
      one: '# 個任務已新增',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskRemovedMessage(Object title) {
    return '已移除任務「$title」';
  }

  @override
  String calendarTasksRemovedMessage(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 個任務已移除',
      one: '# 個任務已移除',
    );
    return '$_temp0';
  }

  @override
  String get calendarTaskRemovedTitle => '任務已移除';

  @override
  String get calendarDeadlinePlaceholder => '設定截止時間（可選）';

  @override
  String get calendarTaskDescriptionHint => '描述（可選）';

  @override
  String get calendarTaskLocationHint => '地點（可選）';

  @override
  String get calendarPickDateLabel => '選擇日期';

  @override
  String get calendarPickTimeLabel => '選擇時間';

  @override
  String get calendarReminderLabel => '提醒';

  @override
  String get calendarEditDayEventTitle => '編輯全天事件';

  @override
  String get calendarNewDayEventTitle => '新建全天事件';

  @override
  String get commonAdd => '新增';

  @override
  String get commonTitle => '標題';

  @override
  String get calendarShareUnavailable => '日曆分享不可用。';

  @override
  String get calendarShareAvailability => '分享可用時間';

  @override
  String get calendarShortcutUndo => 'Ctrl/Cmd+Z';

  @override
  String get calendarShortcutRedo => 'Ctrl/Cmd+Shift+Z';

  @override
  String commonShortcutTooltip(Object tooltip, Object shortcut) {
    return '$tooltip（$shortcut）';
  }

  @override
  String get calendarDragCanceled => '拖曳已取消';

  @override
  String get calendarDensity => '日曆密度';

  @override
  String get calendarZoomLabelCompact => '精簡';

  @override
  String get calendarZoomLabelComfort => '舒適';

  @override
  String get calendarZoomLabelExpanded => '擴展';

  @override
  String calendarZoomLabelMinutes(Object minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get calendarGuestModeNotice => '訪客模式 - 任務只會儲存在此裝置上';

  @override
  String get calendarGuestTryAction => '試用訪客行事曆';

  @override
  String get calendarGuestSignUpToSync => '註冊以同步';

  @override
  String get calendarGuestExportNoData => '沒有可匯出的日曆資料。';

  @override
  String get calendarGuestExportTitle => '匯出訪客日曆';

  @override
  String get calendarGuestExportShareSubject => 'Axichat 訪客日曆匯出';

  @override
  String calendarGuestExportShareText(Object format) {
    return 'Axichat 訪客日曆匯出（$format）';
  }

  @override
  String calendarGuestExportFailed(Object error) {
    return '匯出日曆失敗：$error';
  }

  @override
  String get calendarGuestImportTitle => '匯入日曆';

  @override
  String get calendarGuestImportWarningMessage => '匯入會合併資料並覆蓋目前日曆中相符的項目。繼續？';

  @override
  String get calendarGuestImportConfirmLabel => '匯入';

  @override
  String get calendarGuestImportFileAccessError => '無法存取所選檔案。';

  @override
  String get calendarGuestImportNoData => '所選檔案未偵測到日曆資料。';

  @override
  String get calendarGuestImportFailed => '匯入未能套用變更。';

  @override
  String get calendarGuestImportSuccess => '已匯入日曆資料。';

  @override
  String get calendarGuestImportNoTasks => '所選檔案未偵測到任務。';

  @override
  String calendarGuestImportTasksSuccess(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# 個任務',
      one: '# 個任務',
    );
    return '已匯入 $_temp0。';
  }

  @override
  String calendarGuestImportError(Object error) {
    return '匯入失敗：$error';
  }

  @override
  String get blocklistEmpty => '未封鎖任何人';

  @override
  String get chatMessageSubjectLabel => '主旨';

  @override
  String get chatMessageRecipientsLabel => '收件人';

  @override
  String get chatMessageAlsoSentToLabel => '亦發送給';

  @override
  String chatMessageFromLabel(Object sender) {
    return '來自 $sender';
  }

  @override
  String get chatMessageReactionsLabel => '回應';

  @override
  String get commonClearSelection => '清除選取';

  @override
  String commonSelectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個',
      one: '$count 個',
    );
    return '已選取 $_temp0';
  }

  @override
  String get profileDeviceFingerprint => 'OMEMO 裝置指紋';

  @override
  String get profileFingerprintUnavailable => '指紋不可用';

  @override
  String get axiVersionCurrentFeatures => '目前功能：';

  @override
  String get axiVersionCurrentFeaturesList => '訊息、狀態';

  @override
  String get axiVersionComingNext => '即將推出：';

  @override
  String get axiVersionComingNextList => '群聊、多媒體';

  @override
  String get commonMoreOptions => '更多選項';

  @override
  String get commonAreYouSure => '確定嗎？';

  @override
  String get commonAll => '全部';

  @override
  String get languageSystem => '系統';

  @override
  String get languageEnglish => '英文';

  @override
  String get languageGerman => '德文';

  @override
  String get languageSpanish => '西班牙文';

  @override
  String get languageFrench => '法文';

  @override
  String get languageChineseSimplified => '簡體中文';

  @override
  String get languageChineseHongKong => '繁體中文（香港）';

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
  String get transferStageSelecting => '選擇儲存位置';

  @override
  String get transferStageReading => '正在讀取';

  @override
  String get transferStageDecoding => '正在解碼';

  @override
  String get transferStagePreparing => '正在準備';

  @override
  String get transferStageEncoding => '正在編碼';

  @override
  String get transferStageWriting => '正在寫入';

  @override
  String get transferCancelled => '已取消';

  @override
  String get transferSaved => '已儲存';

  @override
  String get transferReplaceTitle => '取代現有檔案？';

  @override
  String transferReplaceMessage(String path) {
    return '取代後，此檔案的原有內容將永久遺失。\n$path';
  }

  @override
  String get transferReplace => '取代';

  @override
  String get transferOpenFolder => '開啟資料夾';

  @override
  String get transferOpenFailed => '無法開啟已儲存的檔案或資料夾。';

  @override
  String transferOpenInFiles(String filename) {
    return '請在「檔案」應用程式中開啟。\n$filename';
  }

  @override
  String get transferFailed => '無法儲存';

  @override
  String get calendarImportFormatsDescription =>
      '匯入 .ics 日曆或還原 Axichat .json 備份。';

  @override
  String get calendarExportIcsDescription => '用於其他日曆應用程式。';

  @override
  String get calendarBackupJsonDescription => '較完整的 Axichat 備份，可在此還原。';

  @override
  String get calendarTransferNoDataExport => '沒有可匯出的日曆資料。';

  @override
  String get calendarTransferExportSubject => 'Axichat 日曆匯出';

  @override
  String calendarTransferExportText(String format) {
    return 'Axichat 日曆匯出（$format）';
  }

  @override
  String get calendarTransferExportReady => '匯出已儲存。';

  @override
  String calendarTransferExportFailed(String error) {
    return '日曆匯出失敗：$error';
  }

  @override
  String get calendarTransferImportWarning =>
      '匯入會新增項目，並將已儲存的變更套用至相符的項目。相符的項目可能會被更新或移除。';

  @override
  String get calendarTransferImportConfirm => '匯入';

  @override
  String get calendarTransferFileAccessFailed => '無法存取所選檔案。';

  @override
  String get calendarTransferNoDataImport => '所選檔案中未偵測到日曆資料。';

  @override
  String get calendarTransferImportFailed => '匯入未能套用變更。';

  @override
  String get calendarTransferImportSuccess => '已匯入日曆資料。';

  @override
  String get calendarTransferNoTasksDetected => '所選檔案中未偵測到工作。';

  @override
  String calendarTransferImportTasksSuccess(int count) {
    return '已匯入 $count 項工作。';
  }

  @override
  String calendarTransferImportFailedWithError(String error) {
    return '匯入失敗：$error';
  }

  @override
  String get calendarAvailabilityWindowsTitle => '可用時段視窗';

  @override
  String get calendarAvailabilityWindowsSubtitle => '定義你想分享的時間範圍。';

  @override
  String get calendarAvailabilityWindowsLabel => '視窗';

  @override
  String get calendarAvailabilityNoWindows => '暫無視窗。';

  @override
  String get calendarAvailabilityWindowLabel => '視窗';

  @override
  String get calendarAvailabilitySummaryLabel => '摘要';

  @override
  String get calendarAvailabilitySummaryHint => '可選標籤';

  @override
  String get calendarAvailabilityNotesLabel => '備註';

  @override
  String get calendarAvailabilityNotesHint => '可選詳細資料';

  @override
  String get calendarAvailabilityAddWindow => '新增視窗';

  @override
  String get calendarAvailabilitySaveWindows => '儲存視窗';

  @override
  String get calendarAvailabilityEmptyWindowsError => '請至少新增一個可用時段視窗。';

  @override
  String get calendarAvailabilityInvalidRangeError => '儲存前請檢查時間範圍。';

  @override
  String get calendarTaskShareTitle => '分享工作';

  @override
  String get calendarTaskShareSubtitle => '將此工作傳送到聊天。';

  @override
  String get calendarTaskShareTarget => '分享給';

  @override
  String get calendarTaskShareMissingChats => '沒有可用的聊天。';

  @override
  String get calendarTaskShareMissingRecipient => '請選擇要分享的聊天。';

  @override
  String get calendarTaskShareServiceUnavailable => '日曆分享不可用。';

  @override
  String get calendarTaskShareSendFailed => '分享工作失敗。';

  @override
  String get calendarTaskShareSuccess => '工作已分享。';

  @override
  String get commonTimeJustNow => '剛剛';

  @override
  String commonTimeMinutesAgo(int count) {
    return '$count 分鐘前';
  }

  @override
  String commonTimeHoursAgo(int count) {
    return '$count 小時前';
  }

  @override
  String commonTimeDaysAgo(int count) {
    return '$count 天前';
  }

  @override
  String commonTimeWeeksAgo(int count) {
    return '$count 週前';
  }

  @override
  String get commonTimeMonthsAgo => '數月前';

  @override
  String get connectivityStatusConnected => '已連線';

  @override
  String get connectivityStatusConnecting => '正在連線...';

  @override
  String get connectivityStatusNotConnected => '未連線。';

  @override
  String get connectivityStatusFailed => '連線失敗。';

  @override
  String get commonShare => '分享';

  @override
  String get commonRecipients => '收件人';

  @override
  String commonRangeLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String get commonOwnerFallback => '擁有者';

  @override
  String commonDurationMinutes(int count) {
    return '$count 分鐘';
  }

  @override
  String commonDurationHours(int count) {
    return '$count 小時';
  }

  @override
  String commonDurationMinutesShort(int count) {
    return '$count分';
  }

  @override
  String commonDurationHoursShort(int count) {
    return '$count小時';
  }

  @override
  String commonDateTimeLabel(String date, String time) {
    return '$date · $time';
  }

  @override
  String get calendarAvailabilityShareTitle => '分享可用性';

  @override
  String get calendarAvailabilityShareSubtitle => '選擇範圍，編輯空閒/忙碌，然後分享。';

  @override
  String get calendarAvailabilityShareChatSubtitle => '選擇範圍，編輯空閒/忙碌，然後在此聊天中分享。';

  @override
  String get calendarAvailabilityShareRangeLabel => '範圍';

  @override
  String get calendarAvailabilityShareEditHint => '點擊可拆分，拖動可調整大小，或切換空閒/忙碌。';

  @override
  String get calendarAvailabilityShareSavePreset => '儲存為預設';

  @override
  String get calendarAvailabilitySharePresetNameTitle => '儲存空閒/忙碌表';

  @override
  String get calendarAvailabilitySharePresetNameLabel => '名稱';

  @override
  String get calendarAvailabilitySharePresetNameHint => '團隊時間';

  @override
  String get calendarAvailabilitySharePresetNameMissing => '輸入名稱以儲存此表。';

  @override
  String get calendarAvailabilityShareInvalidRange => '請選擇有效範圍進行分享。';

  @override
  String get calendarAvailabilityShareMissingJid => '日曆分享不可用。';

  @override
  String get calendarAvailabilityShareRecipientsRequired => '請至少選擇一個收件人。';

  @override
  String get calendarAvailabilityShareMissingChats => '沒有可用的聊天。';

  @override
  String get calendarAvailabilityShareLockedChatUnavailable => '無法將可用性傳送到筆記。';

  @override
  String get calendarAvailabilityShareSuccess => '可用性已分享。';

  @override
  String get calendarAvailabilityShareFailed => '分享可用性失敗。';

  @override
  String get calendarAvailabilityShareUnresolvedTimeZone =>
      '無法解析此日曆的時區。未傳送任何內容。';

  @override
  String get calendarAvailabilityShareNonAbsoluteTime => '只能使用絕對日期和時間分享可用性。';

  @override
  String get calendarAvailabilitySharePartialFailure => '部分分享未傳送成功。';

  @override
  String get calendarAvailabilitySharePresetLabel => '最近的表';

  @override
  String get calendarAvailabilitySharePresetEmpty => '暫無最近的表。';

  @override
  String calendarAvailabilityShareRecentPreset(String range) {
    return '已分享 $range';
  }

  @override
  String get calendarAvailabilityPreviewEmpty => '暫無可用時段。';

  @override
  String calendarAvailabilityPreviewMore(int count) {
    return '以及另外 $count 個';
  }

  @override
  String get calendarTaskTitleRequired => '請先輸入工作標題再繼續。';

  @override
  String calendarTaskTitleTooLong(int max) {
    return '工作標題過長。請使用少於 $max 個字元。';
  }

  @override
  String calendarTaskTitleLimitWarning(int max) {
    return '工作標題限制為 $max 個字元。請縮短此文字或在儲存前將細節移至描述中。';
  }

  @override
  String calendarTaskTitleCharacterCount(int count, int limit) {
    return '$count / $limit 個字元';
  }

  @override
  String get axiVersionWelcomeTitle => '歡迎使用 Axichat';

  @override
  String axiVersionLabel(String version) {
    return 'v$version';
  }

  @override
  String get axiVersionTagAlpha => 'alpha';

  @override
  String get calendarSyncWarningSnapshotTitle => '日曆同步';

  @override
  String get calendarSyncWarningSnapshotMessage =>
      '日曆快照不可用。請從另一部裝置匯出日曆 JSON 並在此匯入以恢復。';

  @override
  String get calendarSyncWarningArchiveTitle => '日曆同步';

  @override
  String get calendarSyncWarningArchiveMessage => '日曆歷史同步未完成。Axichat 會自動重試。';

  @override
  String commonLabelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get calendarAvailabilityRequestTitleFallback => '請求的時間';

  @override
  String get calendarAvailabilityShareFallback => '已分享可用時間';

  @override
  String get calendarAvailabilityRequestFallback => '可用時間請求';

  @override
  String get calendarAvailabilityResponseAcceptedFallback => '可用時間已接受';

  @override
  String get calendarAvailabilityResponseDeclinedFallback => '可用時間已拒絕';

  @override
  String get calendarFreeBusyFree => '空閒';

  @override
  String get calendarFreeBusyBusy => '忙碌';

  @override
  String get calendarFreeBusyTentative => '暫定';

  @override
  String get calendarFreeBusyEditTitle => '編輯可用性';

  @override
  String get calendarFreeBusyEditSubtitle => '調整時間範圍和狀態。';

  @override
  String get calendarFreeBusyToggleLabel => '空閒/忙碌';

  @override
  String get calendarFreeBusySplitLabel => '拆分';

  @override
  String get calendarFreeBusySplitTooltip => '拆分片段';

  @override
  String get calendarFreeBusyMarkFree => '標記為空閒';

  @override
  String get calendarFreeBusyMarkBusy => '標記為忙碌';

  @override
  String get calendarFreeBusyRangeLabel => '範圍';

  @override
  String commonWeekdayDayLabel(String weekday, int day) {
    return '$weekday $day日';
  }

  @override
  String get calendarFragmentChecklistLabel => '清單';

  @override
  String get calendarFragmentChecklistSeparator => ', ';

  @override
  String calendarFragmentChecklistSummary(String summary) {
    return '清單: $summary';
  }

  @override
  String calendarFragmentChecklistSummaryMore(String summary, int count) {
    return '清單: $summary，以及另外 $count 個';
  }

  @override
  String get calendarFragmentRemindersLabel => '提醒';

  @override
  String calendarFragmentReminderStartSummary(String summary) {
    return '開始: $summary';
  }

  @override
  String calendarFragmentReminderDeadlineSummary(String summary) {
    return '截止: $summary';
  }

  @override
  String calendarFragmentRemindersSummary(String summary) {
    return '提醒: $summary';
  }

  @override
  String get calendarFragmentReminderSeparator => ', ';

  @override
  String get calendarFragmentEventTitleFallback => '未命名事件';

  @override
  String calendarFragmentDayEventSummary(String title, String range) {
    return '$title (日間事件: $range)';
  }

  @override
  String calendarFragmentFreeBusySummary(String label, String range) {
    return '$label (視窗: $range)';
  }

  @override
  String get calendarFragmentCriticalPathLabel => '關鍵路徑';

  @override
  String calendarFragmentCriticalPathSummary(String name) {
    return '關鍵路徑: $name';
  }

  @override
  String calendarFragmentCriticalPathProgress(int completed, int total) {
    return '$completed/$total 已完成';
  }

  @override
  String calendarFragmentCriticalPathDetail(String name, String progress) {
    return '$name (關鍵路徑: $progress)';
  }

  @override
  String calendarFragmentAvailabilitySummary(String summary, String range) {
    return '$summary (可用性: $range)';
  }

  @override
  String calendarFragmentAvailabilityFallback(String range) {
    return '可用性: $range';
  }

  @override
  String calendarMonthOverflowMore(int count) {
    return '+$count 更多';
  }

  @override
  String commonPercentLabel(int value) {
    return '$value%';
  }

  @override
  String get commonStart => '開始';

  @override
  String get commonEnd => '結束';

  @override
  String get commonSelectStart => '選擇開始';

  @override
  String get commonSelectEnd => '選擇結束';

  @override
  String get commonTimeLabel => '時間';

  @override
  String get commonListSeparator => '，';

  @override
  String get commonClauseSeparator => '；';

  @override
  String get commonSentenceSeparator => '。';

  @override
  String get commonSentenceTerminator => '。';

  @override
  String commonListAnd(String head, String tail) {
    return '$head和$tail';
  }

  @override
  String get calendarAlarmsTitle => '鬧鐘';

  @override
  String get calendarAlarmsHelper => '提醒會匯出為顯示鬧鐘。';

  @override
  String get calendarAlarmsEmpty => '暫時沒有鬧鐘';

  @override
  String get calendarAlarmAddTooltip => '新增鬧鐘';

  @override
  String get calendarAlarmRemoveTooltip => '移除鬧鐘';

  @override
  String calendarAlarmItemLabel(int index) {
    return '鬧鐘 $index';
  }

  @override
  String get calendarAlarmActionLabel => '動作';

  @override
  String get calendarAlarmActionDisplay => '顯示';

  @override
  String get calendarAlarmActionAudio => '音訊';

  @override
  String get calendarAlarmActionEmail => '電郵';

  @override
  String get calendarAlarmActionProcedure => '程序';

  @override
  String get calendarAlarmActionProcedureHelper => '不會匯入程序鬧鐘操作。';

  @override
  String get calendarAlarmTriggerLabel => '觸發';

  @override
  String get calendarAlarmTriggerRelative => '相對';

  @override
  String get calendarAlarmTriggerAbsolute => '絕對';

  @override
  String get calendarAlarmAbsolutePlaceholder => '選擇日期和時間';

  @override
  String get calendarAlarmRelativeToLabel => '相對於';

  @override
  String get calendarAlarmRelativeToStart => '開始';

  @override
  String get calendarAlarmRelativeToEnd => '結束';

  @override
  String get calendarAlarmDirectionLabel => '方向';

  @override
  String get calendarAlarmDirectionBefore => '之前';

  @override
  String get calendarAlarmDirectionAfter => '之後';

  @override
  String get calendarAlarmOffsetLabel => '偏移';

  @override
  String get calendarAlarmOffsetHint => '數量';

  @override
  String get calendarAlarmRepeatLabel => '重複';

  @override
  String get calendarAlarmRepeatCountHint => '次數';

  @override
  String get calendarAlarmRepeatEveryLabel => '每';

  @override
  String get calendarAlarmRecipientsLabel => '收件人';

  @override
  String get calendarAlarmRecipientAddressHint => '新增電郵';

  @override
  String get calendarAlarmRecipientNameHint => '名稱（可選）';

  @override
  String get calendarAlarmRecipientRemoveTooltip => '移除收件人';

  @override
  String calendarAlarmRecipientDisplay(String name, String address) {
    return '$name <$address>';
  }

  @override
  String get calendarAlarmAcknowledgedLabel => '已確認';

  @override
  String get calendarAlarmUnitMinutes => '分鐘';

  @override
  String get calendarAlarmUnitHours => '小時';

  @override
  String get calendarAlarmUnitDays => '天';

  @override
  String get calendarAlarmUnitWeeks => '週';

  @override
  String get taskShareTitleFallback => '未命名任務';

  @override
  String taskShareTitleLabel(String title) {
    return '任務 \"$title\"';
  }

  @override
  String taskShareTitleWithQualifiers(String title, String qualifiers) {
    return '任務 \"$title\"（$qualifiers）';
  }

  @override
  String get taskShareQualifierDone => '完成';

  @override
  String get taskSharePriorityImportant => '重要';

  @override
  String get taskSharePriorityUrgent => '緊急';

  @override
  String get taskSharePriorityCritical => '關鍵';

  @override
  String taskShareLocationClause(String location) {
    return ' 在$location';
  }

  @override
  String get taskShareScheduleNoTime => ' 無固定時間';

  @override
  String taskShareScheduleSameDay(
    String date,
    String startTime,
    String endTime,
  ) {
    return ' 於$date $startTime到$endTime';
  }

  @override
  String taskShareScheduleRange(String startDateTime, String endDateTime) {
    return ' 從$startDateTime到$endDateTime';
  }

  @override
  String taskShareScheduleStartDuration(
    String date,
    String time,
    String duration,
  ) {
    return ' 於$date $time，持續$duration';
  }

  @override
  String taskShareScheduleStart(String date, String time) {
    return ' 於$date $time';
  }

  @override
  String taskShareScheduleEnding(String dateTime) {
    return ' 結束於$dateTime';
  }

  @override
  String get taskShareRecurrenceEveryOtherDay => ' 每隔一天';

  @override
  String taskShareRecurrenceEveryDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count天',
      one: '天',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeekdays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count個工作日',
      one: '個工作日',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count週',
      one: '週',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count個月',
      one: '個月',
    );
    return ' 每$_temp0';
  }

  @override
  String get taskShareRecurrenceEveryOtherYear => ' 每隔一年';

  @override
  String taskShareRecurrenceEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count年',
      one: '年',
    );
    return ' 每$_temp0';
  }

  @override
  String taskShareRecurrenceOnDays(String days) {
    return ' 在$days';
  }

  @override
  String taskShareRecurrenceUntil(String date) {
    return ' 直到$date';
  }

  @override
  String taskShareRecurrenceCount(int count) {
    return ' 共$count次';
  }

  @override
  String taskShareDeadlineClause(String dateTime) {
    return '，截止到$dateTime';
  }

  @override
  String taskShareNotesClause(String notes) {
    return ' 備註：$notes。';
  }

  @override
  String taskShareChangesClause(String changes) {
    return ' 變更：$changes';
  }

  @override
  String taskShareOverrideMoveTo(String dateTime) {
    return '移到$dateTime';
  }

  @override
  String taskShareOverrideDuration(String duration) {
    return '持續$duration';
  }

  @override
  String taskShareOverrideEndAt(String dateTime) {
    return '結束於$dateTime';
  }

  @override
  String taskShareOverridePriority(String priority) {
    return '優先級$priority';
  }

  @override
  String get taskShareOverrideCancelled => '已取消';

  @override
  String get taskShareOverrideDone => '完成';

  @override
  String taskShareOverrideRenameTo(String title) {
    return '重新命名為\"$title\"';
  }

  @override
  String taskShareOverrideNotes(String notes) {
    return '備註\"$notes\"';
  }

  @override
  String taskShareOverrideLocation(String location) {
    return '位置\"$location\"';
  }

  @override
  String get taskShareOverrideNoChanges => '無變更';

  @override
  String taskShareOverrideSegment(String dateTime, String actions) {
    return '在$dateTime：$actions';
  }

  @override
  String get calendarTaskCopiedToClipboard => '任務已複製到剪貼簿';

  @override
  String get calendarTaskSplitRequiresSchedule => '任務必須已排程才能分拆。';

  @override
  String get calendarTaskSplitTooShort => '任務太短，無法分拆。';

  @override
  String get calendarTaskSplitUnable => '無法在該時間分拆任務。';

  @override
  String get calendarDayEventsLabel => '當天事件';

  @override
  String get calendarCompletedLabel => '已完成';

  @override
  String get calendarDeadlineDueToday => '今天到期';

  @override
  String get calendarDeadlineDueTomorrow => '明天到期';

  @override
  String get calendarExportTasksFilePrefix => 'axichat_renwu';

  @override
  String get chatTaskViewTitle => '任務詳情';

  @override
  String get chatTaskViewSubtitle => '日曆附件。';

  @override
  String get chatTaskViewPreviewLabel => '預覽';

  @override
  String get chatTaskViewActionsLabel => '任務操作';

  @override
  String get chatTaskViewCopyLabel => '複製到日曆';

  @override
  String get chatTaskCopyTitle => '複製任務';

  @override
  String get chatTaskCopySubtitle => '選擇要接收的日曆。';

  @override
  String get chatTaskCopyPreviewLabel => '預覽';

  @override
  String get chatTaskCopyCalendarsLabel => '日曆';

  @override
  String get chatTaskCopyPersonalLabel => '加入到個人日曆';

  @override
  String get chatTaskCopyChatLabel => '加入到聊天日曆';

  @override
  String get chatTaskCopyConfirmLabel => '複製';

  @override
  String get chatTaskCopyMissingSelectionMessage => '至少選擇一個日曆。';

  @override
  String get chatCriticalPathCopyTitle => '複製關鍵路徑';

  @override
  String get chatCriticalPathCopySubtitle => '選擇要接收的日曆。';

  @override
  String get chatCriticalPathCopyPreviewLabel => '預覽';

  @override
  String get chatCriticalPathCopyCalendarsLabel => '日曆';

  @override
  String get chatCriticalPathCopyPersonalLabel => '加入到個人日曆';

  @override
  String get chatCriticalPathCopyChatLabel => '加入到聊天日曆';

  @override
  String get chatCriticalPathCopyConfirmLabel => '複製';

  @override
  String get chatCriticalPathCopyMissingSelectionMessage => '至少選擇一個日曆。';

  @override
  String get chatCriticalPathCopyUnavailableMessage => '日曆無法使用。';

  @override
  String get chatCriticalPathCopySuccessMessage => '關鍵路徑已複製。';

  @override
  String commonBulletLabel(String text) {
    return '• $text';
  }

  @override
  String get chatFilterTitle => '顯示的訊息';

  @override
  String get chatFilterDirectOnlyLabel => '僅限直接';

  @override
  String get chatFilterAllLabel => '全部';

  @override
  String get calendarFragmentTaskLabel => '任務';

  @override
  String get calendarFragmentDayEventLabel => '全天事件';

  @override
  String get calendarFragmentFreeBusyLabel => '空閒/忙碌';

  @override
  String get calendarFragmentAvailabilityLabel => '可用性';

  @override
  String get calendarFragmentScheduledLabel => '已排程';

  @override
  String get calendarFragmentDueLabel => '到期';

  @override
  String get calendarFragmentUntitledLabel => '未命名';

  @override
  String get calendarFragmentChecklistBullet => '- ';

  @override
  String commonAndMoreLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '還有$count項',
      one: '還有1項',
    );
    return '$_temp0';
  }

  @override
  String get commonBulletSymbol => '• ';

  @override
  String get commonLabelSeparator => '：';

  @override
  String get commonUnknownLabel => '未知';

  @override
  String get commonYesLabel => '是';

  @override
  String get commonNoLabel => '否';

  @override
  String get commonBadgeOverflowLabel => '99+';

  @override
  String get commonEllipsis => '…';

  @override
  String get chatMessageDetailsSenderLabel => '發送者地址';

  @override
  String get chatMessageEncrypted => '已加密訊息';

  @override
  String get chatMessageUnencrypted => '未加密訊息';

  @override
  String get chatMessageDetailsMetadataLabel => '訊息中繼資料';

  @override
  String get chatMessageDetailsHeadersLabel => '原始標頭';

  @override
  String get chatMessageDetailsHeadersActionLabel => '查看標頭';

  @override
  String get chatMessageDetailsHeadersNote => '標頭來自原始 RFC822 訊息。';

  @override
  String get chatMessageDetailsHeadersLoadingLabel => '正在載入標頭...';

  @override
  String get chatMessageDetailsHeadersUnavailableLabel => '標頭不可用。';

  @override
  String get chatMessageDetailsDebugDumpLabel => 'Delta 偵錯傾印';

  @override
  String get chatMessageDetailsDebugDumpActionLabel => '查看偵錯傾印';

  @override
  String get chatMessageDetailsDebugDumpNote =>
      '顯示 Axichat 儲存的欄位以及 Delta 解析出的訊息內容。這不是完整的原始 MIME 來源。';

  @override
  String get chatMessageDetailsDebugDumpLoadingLabel => '正在載入偵錯傾印...';

  @override
  String get chatMessageDetailsDebugDumpUnavailableLabel => '偵錯傾印不可用。';

  @override
  String get chatMessageDetailsStanzaIdLabel => '訊節 ID';

  @override
  String get chatMessageDetailsOriginIdLabel => '來源 ID';

  @override
  String get chatMessageDetailsOccupantIdLabel => '成員 ID';

  @override
  String get chatMessageDetailsDeltaAccountIdLabel => 'Delta 帳號 ID';

  @override
  String get chatMessageDetailsDeltaIdLabel => 'Delta 訊息 ID';

  @override
  String get chatMessageDetailsLocalIdLabel => '本機訊息 ID';

  @override
  String get chatCalendarFragmentShareDeniedMessage => '你的角色無法使用此房間的日曆卡片。';

  @override
  String get chatAvailabilityRequestAccountMissingMessage => '目前無法使用可用性請求。';

  @override
  String get chatAvailabilityRequestEmailUnsupportedMessage => '電郵聊天不支援可用性。';

  @override
  String get chatAvailabilityRequestInvalidRangeMessage => '可用性請求時間無效。';

  @override
  String get chatAvailabilityRequestCalendarUnavailableMessage => '日曆不可用。';

  @override
  String get chatAvailabilityRequestChatCalendarUnavailableMessage =>
      '聊天日曆不可用。';

  @override
  String get chatAvailabilityRequestTaskTitleFallback => '請求的時間';

  @override
  String get chatSenderAddressPrefix => 'JID: ';

  @override
  String get chatRecipientVisibilityCcLabel => '副本';

  @override
  String get chatEmailDeliveryInfoLabel => '電郵傳送方式';

  @override
  String get chatInviteRoomFallbackLabel => '群聊';

  @override
  String get chatInviteBodyLabel => '你已被邀請加入群聊';

  @override
  String get chatInviteRevokedLabel => '邀請已撤銷';

  @override
  String get chatInviteAcceptedLabel => '邀請已接受';

  @override
  String chatInviteActionLabel(String roomName) {
    return '加入「$roomName」';
  }

  @override
  String get chatInviteActionFallbackLabel => '加入';

  @override
  String get chatInviteConfirmTitle => '接受邀請？';

  @override
  String chatInviteConfirmMessage(String roomName) {
    return '加入「$roomName」？';
  }

  @override
  String get chatInviteConfirmLabel => '接受';

  @override
  String get chatChooseTextToAddHint => '選擇要傳送到日曆的訊息內容，或先編輯它。';

  @override
  String get chatAttachmentAutoDownloadLabel => '自動下載附件';

  @override
  String get chatAttachmentAutoDownloadHintOn => '此聊天中的附件將自動下載。';

  @override
  String get chatAttachmentAutoDownloadHintOff => '附件會被阻止，直到你批准為止。';

  @override
  String chatAttachmentCaption(String filename, String size) {
    return '📎 $filename（$size）';
  }

  @override
  String get chatAttachmentFallbackLabel => '附件';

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
  String get chatAttachmentTooLargeMessageDefault => '附件超過伺服器限制。';

  @override
  String chatAttachmentTooLargeMessage(String limit) {
    return '附件超過伺服器限制（$limit）。';
  }

  @override
  String chatMessageErrorWithBody(String label, String body) {
    return '$label：\"$body\"';
  }

  @override
  String get chatUnreadDividerLabel => '未讀';

  @override
  String get chatEmailEncryptionStatusLabel => '電郵已端對端加密。';

  @override
  String get messageErrorServiceUnavailableTooltip => '服務出現暫時性問題。';

  @override
  String get messageErrorServiceUnavailable => '服務不可用';

  @override
  String get messageErrorServerNotFound => '找不到伺服器';

  @override
  String get messageErrorServerTimeout => '伺服器逾時';

  @override
  String get messageErrorUnknown => '未知錯誤';

  @override
  String get messageErrorNotEncryptedForDevice => '未為此裝置加密';

  @override
  String get messageErrorMalformedKey => '加密金鑰格式錯誤';

  @override
  String get messageErrorUnknownSignedPrekey => '未知的已簽署預金鑰';

  @override
  String get messageErrorNoDeviceSession => '沒有裝置工作階段';

  @override
  String get messageErrorSkippingTooManyKeys => '跳過的金鑰過多';

  @override
  String get messageErrorInvalidHmac => '無效的 HMAC';

  @override
  String get messageErrorMalformedCiphertext => '密文格式錯誤';

  @override
  String get messageErrorNoKeyMaterial => '缺少金鑰材料';

  @override
  String get messageErrorNoDecryptionKey => '缺少解密金鑰';

  @override
  String get messageErrorInvalidKex => '無效的金鑰交換';

  @override
  String get messageErrorUnknownOmemo => '未知的 OMEMO 錯誤';

  @override
  String get messageErrorInvalidAffixElements => '無效的附加元素';

  @override
  String get messageErrorEmptyDeviceList => '裝置清單為空';

  @override
  String get messageErrorOmemoUnsupported => '不支援 OMEMO';

  @override
  String get messageErrorEncryptionFailure => '加密失敗';

  @override
  String get messageErrorInvalidEnvelope => '無效的信封';

  @override
  String get messageErrorFileDownloadFailure => '檔案下載失敗';

  @override
  String get messageErrorFileUploadFailure => '檔案上傳失敗';

  @override
  String get messageErrorFileDecryptionFailure => '檔案解密失敗';

  @override
  String get messageErrorFileEncryptionFailure => '檔案加密失敗';

  @override
  String get messageErrorPlaintextFileInOmemo => 'OMEMO 訊息包含明文檔案';

  @override
  String get chatEmailDeliveryFailed => '電郵傳送失敗';

  @override
  String get chatXmppDeliveryFailed => 'XMPP 傳送失敗';

  @override
  String get chatDeliveryKnownXmpp => '此聯絡人使用 XMPP。請嘗試透過 XMPP 傳送。';

  @override
  String get chatDeliveryTryXmpp => '如果此聯絡人使用 XMPP，請嘗試透過 XMPP 傳送。';

  @override
  String get chatDeliveryKnownEmail => '此聯絡人使用電郵。請嘗試傳送電郵。';

  @override
  String get chatDeliveryTryEmail => '如果此聯絡人可透過此地址接收電郵，請嘗試傳送電郵。';

  @override
  String get messageErrorEmailSendFailure => '電郵傳送失敗';

  @override
  String get messageErrorEmailAttachmentTooLarge => '電郵附件過大';

  @override
  String get messageErrorEmailRecipientRejected => '電郵收件人被拒絕';

  @override
  String get messageErrorEmailAuthenticationFailed => '電郵驗證失敗';

  @override
  String get messageErrorEmailBounced => '電郵被退回';

  @override
  String get messageErrorEmailThrottled => '電郵傳送受限';

  @override
  String get messageErrorNotDelivered => '未送達';

  @override
  String get messageErrorOmemoOwnDeviceUnavailable =>
      'Axichat 無法發佈此裝置的加密金鑰。請重新連線後再試。';

  @override
  String get messageErrorOmemoRecipientUnavailable =>
      '此收件人沒有發佈可用的加密裝置。他們可能需要開啟支援 OMEMO 的用戶端。';

  @override
  String get messageErrorOmemoRecipientKeyUnavailable =>
      '暫時無法取得收件人的加密金鑰。請稍後再試。';

  @override
  String get messageErrorOmemoUntrustedDevice => '收件人有一部不受信任的加密裝置。';

  @override
  String get messageErrorOmemoCompromisedDevice => '收件人有一部標記為已洩露的裝置。';

  @override
  String get chatEmailResendFailedDetails => '無法重新傳送電郵。';

  @override
  String get authEnableXmppOrSmtp => '請啟用 XMPP 或 SMTP 後繼續。';

  @override
  String get authUsernamePasswordMismatch => '請輸入用戶名稱和密碼。';

  @override
  String get authStoredCredentialsOutdated => '已儲存的憑證已過期。請手動登入。';

  @override
  String get authMissingDatabaseSecrets =>
      '此帳號缺少本機資料庫密鑰。Axichat 無法開啟你現有的聊天。請還原原始安裝或重設本機資料後繼續。';

  @override
  String get authInvalidCredentials => '使用者名稱或密碼錯誤';

  @override
  String get authGenericError => '發生錯誤。請稍後再試。';

  @override
  String get authConnectionUnavailable => '無法連線。請檢查互聯網連線後再試。';

  @override
  String get authStorageLocked => '儲存空間被另一個 Axichat 實例鎖定。請關閉其他視窗或程序後再試。';

  @override
  String get authCredentialStorageUnavailable =>
      '安全憑證儲存空間無法使用。請重新啟動 Axichat 後再試。';

  @override
  String get authLoginCredentialsStorageFailed =>
      '此裝置無法儲存登入憑證。下次開啟應用程式時，你可能需要重新登入。';

  @override
  String get authEmailServerUnreachable => '無法連線到電郵伺服器。請再試一次。';

  @override
  String get authEmailSetupFailed => '電郵設定失敗。請再試一次。';

  @override
  String get authEmailPasswordMissing => '缺少已儲存的電郵密碼。請手動登入。';

  @override
  String get authEmailAuthFailed => '電郵驗證失敗。請重新登入。';

  @override
  String get signupContactAdmin => '註冊時發生問題。請聯絡你的伺服器管理員。';

  @override
  String get signupFailedTryAgain => '註冊失敗，請稍後再試。';

  @override
  String get authPasswordMismatch => '兩次輸入的新密碼不一致。';

  @override
  String get authPasswordChangeEmailNotReady => '請先連接電郵，再更改密碼。';

  @override
  String get authPasswordChangeDisabled => '此帳號已停用密碼變更。';

  @override
  String get authPasswordChangeRejected => '目前密碼不正確，或新密碼不符合伺服器要求。';

  @override
  String get authPasswordChangeFailed => '無法變更密碼。請稍後再試。';

  @override
  String get authPasswordChangeSuccess => '密碼已成功變更。';

  @override
  String get authPasswordChangeReconnectPending => '密碼已變更。電子郵件正在背景重新連線。';

  @override
  String get authPasswordIncorrect => '密碼錯誤。請再試一次。';

  @override
  String get authDeviceOnlyPasswordUnavailable => '由裝置管理的密碼在此裝置上不可用。無法復原帳戶。';

  @override
  String get authAccountNotFound => '找不到帳號。';

  @override
  String get authAccountAlreadyExists => '帳號已存在。';

  @override
  String get authAccountDeletionDisabled => '此帳號已停用刪除功能。';

  @override
  String get authSelfHostedAccountDeletionNotice => '如需刪除此自行託管的帳戶，請聯絡你的伺服器管理員。';

  @override
  String get authAccountDeletionFailed => '無法刪除帳號。請稍後再試。';

  @override
  String get authDemoModeFailed => '啟動示範模式失敗。請再試一次。';

  @override
  String authLoginBackoff(Object seconds) {
    return '嘗試次數過多。請等待 $seconds 秒後再試。';
  }

  @override
  String get signupAvatarCropTitle => '裁剪與聚焦';

  @override
  String get signupAvatarCropHint => '最終頭像只會顯示圓圈內的區域。';

  @override
  String get xmppOperationPubSubBookmarksStart => '正在同步書籤...';

  @override
  String get xmppOperationPubSubBookmarksSuccess => '書籤已同步';

  @override
  String get xmppOperationPubSubBookmarksFailure => '書籤同步失敗';

  @override
  String get xmppOperationPubSubConversationsStart => '正在同步聊天清單...';

  @override
  String get xmppOperationPubSubConversationsSuccess => '聊天清單已同步';

  @override
  String get xmppOperationPubSubConversationsFailure => '聊天清單同步失敗';

  @override
  String get xmppOperationPubSubDraftsStart => '正在同步草稿...';

  @override
  String get xmppOperationPubSubDraftsSuccess => '草稿已同步';

  @override
  String get xmppOperationPubSubDraftsFailure => '草稿同步失敗';

  @override
  String get xmppOperationDraftSaveStart => '正在儲存草稿...';

  @override
  String get xmppOperationDraftSaveSuccess => '草稿已儲存';

  @override
  String get xmppOperationDraftSaveFailure => '草稿儲存失敗';

  @override
  String get xmppOperationPubSubSpamStart => '正在同步垃圾訊息清單...';

  @override
  String get xmppOperationPubSubSpamSuccess => '垃圾訊息清單已同步';

  @override
  String get xmppOperationPubSubSpamFailure => '垃圾訊息清單同步失敗';

  @override
  String get xmppOperationPubSubEmailBlocklistStart => '正在同步電郵封鎖清單...';

  @override
  String get xmppOperationPubSubEmailBlocklistSuccess => '電郵封鎖清單已同步';

  @override
  String get xmppOperationPubSubEmailBlocklistFailure => '電郵封鎖清單同步失敗';

  @override
  String get xmppOperationPubSubCalendarSnapshotStart => '正在同步日曆...';

  @override
  String get xmppOperationPubSubCalendarSnapshotSuccess => '日曆已同步';

  @override
  String get xmppOperationPubSubCalendarSnapshotFailure => '日曆同步失敗';

  @override
  String get xmppOperationPubSubAvatarMetadataStart => '正在同步頭像詳細資料...';

  @override
  String get xmppOperationPubSubAvatarMetadataSuccess => '頭像詳細資料已同步';

  @override
  String get xmppOperationPubSubAvatarMetadataFailure => '頭像詳細資料同步失敗';

  @override
  String get xmppOperationPubSubFetchStart => '正在同步帳戶更新...';

  @override
  String get xmppOperationPubSubFetchSuccess => '帳戶更新已同步';

  @override
  String get xmppOperationPubSubFetchFailure => '帳戶更新同步失敗';

  @override
  String get xmppOperationMamLoginStart => '正在同步訊息...';

  @override
  String get xmppOperationMamLoginSuccess => '訊息已同步';

  @override
  String get xmppOperationMamLoginFailure => '訊息同步失敗';

  @override
  String get xmppOperationMamGlobalStart => '正在同步完整歷史記錄...';

  @override
  String get xmppOperationMamGlobalSuccess => '歷史記錄已同步';

  @override
  String get xmppOperationMamGlobalFailure => '歷史記錄同步失敗';

  @override
  String get xmppOperationMamMucStart => '正在同步聊天室歷史記錄...';

  @override
  String get xmppOperationMamMucSuccess => '聊天室歷史記錄已同步';

  @override
  String get xmppOperationMamMucFailure => '聊天室歷史記錄同步失敗';

  @override
  String get xmppOperationMamFetchStart => '正在擷取封存訊息...';

  @override
  String get xmppOperationMamFetchSuccess => '封存已擷取';

  @override
  String get xmppOperationMamFetchFailure => '封存擷取失敗';

  @override
  String get xmppOperationMucCreateStart => '正在建立聊天室...';

  @override
  String get xmppOperationMucCreateSuccess => '聊天室已建立';

  @override
  String get xmppOperationMucCreateFailure => '建立聊天室失敗';

  @override
  String get xmppOperationMucJoinStart => '正在加入聊天室...';

  @override
  String get xmppOperationMucJoinSuccess => '已加入聊天室';

  @override
  String get xmppOperationMucJoinFailure => '加入聊天室失敗';

  @override
  String get xmppOperationMucAvatarUpdateStart => '正在更新聊天室頭像...';

  @override
  String get xmppOperationMucAvatarUpdateSuccess => '聊天室頭像已更新';

  @override
  String get xmppOperationMucAvatarUpdateFailure => '更新聊天室頭像失敗';

  @override
  String get xmppOperationSelfAvatarPublishStart => '正在發佈頭像...';

  @override
  String get xmppOperationSelfAvatarPublishSuccess => '頭像已發佈';

  @override
  String get xmppOperationSelfAvatarPublishFailure => '發佈頭像失敗';

  @override
  String get xmppOperationOmemoInitializationStart => '正在準備加密...';

  @override
  String get xmppOperationOmemoInitializationSuccess => '加密已就緒';

  @override
  String get xmppOperationOmemoInitializationFailure => '加密設定失敗';

  @override
  String get xmppOperationOmemoDeviceMaintenanceStart => '正在更新加密裝置...';

  @override
  String get xmppOperationOmemoDeviceMaintenanceSuccess => '加密裝置已更新';

  @override
  String get xmppOperationOmemoDeviceMaintenanceFailure => '加密裝置更新失敗';

  @override
  String get xmppOperationOmemoDeviceRefreshStart => '正在重新整理加密裝置...';

  @override
  String get xmppOperationOmemoDeviceRefreshSuccess => '加密裝置已重新整理';

  @override
  String get xmppOperationOmemoDeviceRefreshFailure => '加密裝置重新整理失敗';

  @override
  String get xmppOperationOmemoSessionStart => '正在準備安全工作階段...';

  @override
  String get xmppOperationOmemoSessionSuccess => '安全工作階段已就緒';

  @override
  String get xmppOperationOmemoSessionFailure => '安全工作階段設定失敗';

  @override
  String xmppOperationProgressSummary(String label, int succeeded, int total) {
    return '$label（$succeeded/$total）';
  }

  @override
  String get xmppOperationOmemoPreKeyRotationStart => '正在輪換加密預先金鑰...';

  @override
  String get xmppOperationOmemoPreKeyRotationSuccess => '加密預先金鑰已輪換';

  @override
  String get xmppOperationOmemoPreKeyRotationFailure => '加密預先金鑰輪換失敗';

  @override
  String get chatCapabilityReadReceipts => '已讀回條';

  @override
  String get chatCapabilityTypingIndicators => '正在輸入提示';

  @override
  String get chatCapabilityMessageHistory => '訊息記錄';

  @override
  String get chatCapabilityGroupChat => '群組聊天';

  @override
  String get chatSettingsCapabilitiesTitle => '功能';

  @override
  String chatSettingsCapabilitiesUpdated(Object timestamp) {
    return '上次檢查：$timestamp';
  }

  @override
  String get chatSettingsCapabilitiesEmpty => '未回報任何功能';

  @override
  String get commonChange => '更改';

  @override
  String get commonRefresh => '重新整理';

  @override
  String get authForgotUsernameOrPassword => '忘記用戶名或密碼？';

  @override
  String get authAccountRepairRequired => '帳號需要修復。請聯絡支援人員或你的伺服器管理員。';

  @override
  String get authIdempotencyConflict => '此請求與上一次嘗試不再相符。請檢查表單並再試一次。';

  @override
  String get authRateLimited => '嘗試次數過多。請稍後再試。';

  @override
  String get signupAxiImUnavailableDescription =>
      'Axichat 仍處於低調運行階段，因此無法在應用程式內建立 axi.im 帳號。';

  @override
  String get recoveryTitle => '帳號復原';

  @override
  String get recoverySettingsTitle => '帳號復原';

  @override
  String get recoverySettingsDescription => '查看或更改此 axi.im 帳號的復原方式。';

  @override
  String get recoverySettingsPasswordDescription => '輸入密碼以管理帳戶復原方式。';

  @override
  String get recoveryWelcomeTitle => '設定帳號復原';

  @override
  String get recoveryWelcomeDescription => '加入復原電郵或驗證器應用程式，用於密碼重設。';

  @override
  String get recoveryAddEmailAction => '加入復原電郵';

  @override
  String get recoveryAddTotpAction => '加入驗證器應用程式';

  @override
  String get recoverySkipForNow => '暫時略過';

  @override
  String get recoveryChooseMethod => '選擇復原方式';

  @override
  String get recoveryEmailCodeAction => '電郵驗證碼';

  @override
  String get recoveryAuthenticatorCodeAction => '驗證器驗證碼';

  @override
  String get recoveryUsernamePlaceholder => '用戶名或 axi.im 地址';

  @override
  String get recoveryAxiAccountRequired => '請輸入 axi.im 帳號。';

  @override
  String get recoveryEmailPlaceholder => '復原電郵';

  @override
  String get recoveryEmailRequired => '請輸入復原電郵。';

  @override
  String recoveryCodeLabel(int length) {
    return '$length 位驗證碼';
  }

  @override
  String get recoveryCodeRequired => '請輸入驗證碼。';

  @override
  String get recoveryCodeIncomplete => '請輸入 6 位驗證碼。';

  @override
  String get recoveryNeutralEmailSent => '如果帳戶與復原電郵相符，驗證碼已傳送。請檢查收件匣及垃圾郵件資料夾。';

  @override
  String get recoveryAuthenticatorCodeHint => '請輸入驗證器應用程式中的驗證碼。';

  @override
  String get recoveryNewPasswordHint => '為此帳號選擇新密碼。';

  @override
  String get recoveryPasswordResetComplete => '密碼已重設。你可以使用新密碼登入。';

  @override
  String get recoveryRestartRequired => '請重新開始帳號復原並再試一次。';

  @override
  String get recoveryInvalidCode => '驗證碼無效。';

  @override
  String get recoveryChallengeExpired => '該驗證碼已過期。請重新開始此步驟。';

  @override
  String get recoveryChallengeFailed => '錯誤驗證碼次數過多。請重新開始此步驟。';

  @override
  String get recoveryNotConfigured => '此帳號未設定帳號復原。';

  @override
  String get recoveryGenericError => '帳號復原失敗。請再試一次。';

  @override
  String get recoveryEmailTitle => '復原電郵';

  @override
  String get recoveryTotpTitle => '驗證器應用程式';

  @override
  String get recoveryEnabled => '已啟用';

  @override
  String get recoveryNotSet => '未設定';

  @override
  String get recoveryEmailSetupCodeHint => '輸入傳送至復原電郵的驗證碼。如未收到，請檢查垃圾郵件資料夾。';

  @override
  String get recoveryTotpSetupHint => '將此密鑰加入你的驗證器應用程式，然後輸入 6 位驗證碼。';

  @override
  String get recoveryTotpSetupStartHint => '為此帳號產生驗證器密鑰，然後輸入應用程式中的 6 位驗證碼。';

  @override
  String get recoveryCreateNewTotpAction => '新建';

  @override
  String get recoveryRemoveEmailTitle => '移除復原電郵';

  @override
  String get recoveryRemoveTotpTitle => '移除驗證器應用程式';

  @override
  String get recoveryRemoveConfirmMessage => '移除此復原方式？';

  @override
  String get calendarSyncedReminderNoticeTitle => '提醒通知已關閉';

  @override
  String get calendarSyncedReminderNoticeMessage => '請允許傳送通知，以便接收提醒。';

  @override
  String get calendarReminderAlarmPermissionMessage =>
      '請允許使用「鬧鐘和提醒」，以便在 Axichat 關閉時接收提醒。';

  @override
  String get calendarSyncedReminderEnableAction => '啟用';

  @override
  String get calendarReminderLimitedTitle => '提醒受限';

  @override
  String get calendarReminderCapacityMessage =>
      '此裝置一次可安排的提醒數量有限。請定期開啟 Axichat，以便有空位時安排更多提醒。';

  @override
  String get calendarReminderAppOnlyMessage => '請保持 Axichat 運作，以便在此裝置上接收提醒。';

  @override
  String get calendarReminderAppOnlyCapacityMessage =>
      '部分提醒正在等候空位。請保持 Axichat 運作，以便接收提醒並安排後續提醒。';

  @override
  String get calendarReminderUnavailableMessage =>
      '此裝置未能安排部分提醒。請重新開啟 Axichat 再試。';

  @override
  String get calendarReminderBeforeStartLabel => '開始前';

  @override
  String get calendarReminderBeforeDeadlineLabel => '截止前';

  @override
  String get calendarReminderAtStartLabel => '開始時';

  @override
  String get calendarReminderAtDeadlineLabel => '截止時';

  @override
  String get calendarReminderAdvancedAlarms => '進階提醒';

  @override
  String get calendarReminderAdvancedAlarmsActive => '已啟用';

  @override
  String get calendarReminderAdvancedAlarmsApplied => '已套用進階提醒';

  @override
  String get calendarReminderNotificationsRequiredTitle => '提醒需要通知權限';

  @override
  String get calendarReminderNotificationsRequiredMessage => '開啟通知，才能在此裝置加入提醒。';

  @override
  String get calendarReminderOpenSettings => '開啟設定';

  @override
  String get calendarReminderMixedLabel => '混合';

  @override
  String get calendarLinkGeoSectionTitle => '連結與位置';

  @override
  String get calendarLinkHint => '連結';

  @override
  String get calendarLatitudeHint => '緯度';

  @override
  String get calendarLongitudeHint => '經度';

  @override
  String get calendarAvailabilityCardShareLabel => '空閒時間';

  @override
  String get calendarAvailabilityCardShareSubtitle => '點一下查看空閒/忙碌。';

  @override
  String get calendarAvailabilityViewerSourceLabel => '比較對象';

  @override
  String get calendarAvailabilityViewerPersonalLabel => '個人日曆';

  @override
  String get calendarAvailabilityViewerChatLabel => '聊天日曆';

  @override
  String calendarAvailabilityViewerChatLabelFor(String label) {
    return '聊天日曆：$label';
  }

  @override
  String get calendarAvailabilityViewerMutualHint => '點一下共同空閒時間以請求。';

  @override
  String get calendarAvailabilityViewerTitleFallback => '空閒/忙碌';

  @override
  String calendarAvailabilityViewerOwnerTitle(String owner) {
    return '$owner 的空閒/忙碌';
  }

  @override
  String calendarAvailabilityViewerBusyFor(String owner) {
    return '忙碌：$owner';
  }

  @override
  String get calendarAvailabilityViewerMutualLabel => '共同';

  @override
  String commonDurationWeeks(int count) {
    return '$count 週';
  }

  @override
  String commonDurationDays(int count) {
    return '$count 日';
  }

  @override
  String get calendarCategoriesSectionTitle => '類別';

  @override
  String get calendarCategoriesHint => '加入類別';

  @override
  String get calendarAttachmentsTitle => '附件';

  @override
  String get calendarChecklistTitle => '清單';

  @override
  String get calendarParticipantRoleChair => '主持人';

  @override
  String get calendarParticipantRoleRequired => '必需';

  @override
  String get calendarParticipantRoleOptional => '選填';

  @override
  String get calendarParticipantRoleNonParticipant => '非參與者';

  @override
  String get calendarParticipantStatusNeedsAction => '需要操作';

  @override
  String get calendarParticipantStatusAccepted => '已接受';

  @override
  String get calendarParticipantStatusDeclined => '已拒絕';

  @override
  String get calendarParticipantStatusTentative => '暫定';

  @override
  String get calendarParticipantStatusDelegated => '已委派';

  @override
  String get calendarParticipantStatusCompleted => '已完成';

  @override
  String get calendarParticipantStatusInProcess => '進行中';

  @override
  String get calendarInvitationStatusTitle => '邀請狀態';

  @override
  String get calendarInvitationMethodLabel => '方法';

  @override
  String get calendarInvitationSequenceLabel => '序列';

  @override
  String get calendarInvitationRequestStatusLabel => '請求狀態';

  @override
  String get meetingRequestsTitle => '會議邀請';

  @override
  String get meetingRequestsEmpty => '沒有會議邀請';

  @override
  String get meetingsTitle => '會議';

  @override
  String get meetingsEmpty => '暫時沒有會議';

  @override
  String get meetingsNewAction => '新增會議';

  @override
  String get meetingsRequestsTab => '邀請';

  @override
  String get meetingsUpcomingTab => '即將開始';

  @override
  String get meetingsHistoryTab => '記錄';

  @override
  String get meetingsUpcomingEmpty => '沒有即將開始的會議';

  @override
  String get meetingsHistoryEmpty => '沒有會議記錄';

  @override
  String get meetingBasicsLabel => '基本資料';

  @override
  String get meetingGuestsLabel => '來賓';

  @override
  String get meetingAccountRequired => '請選擇電郵帳戶。';

  @override
  String get meetingGuestsRequired => '請至少加入一位參與者。';

  @override
  String get meetingTimeZoneInvalid => '請輸入有效時區。';

  @override
  String get meetingDateRangeInvalid => '結束時間必須晚於開始時間。';

  @override
  String get meetingRemovedRecipientsHelp => '傳送此更新時，這些參與者將收到取消通知。';

  @override
  String get meetingPeopleLabel => '參與者';

  @override
  String get meetingGuestRoleRequired => '請在「來賓角色」中為每位來賓選擇「必需」或「選填」。';

  @override
  String get meetingGuestRolesLabel => '來賓角色';

  @override
  String get meetingGuestAddressHint => '加入任何電郵地址';

  @override
  String get meetingRequestResponsesLabel => '請來賓回覆';

  @override
  String get meetingTitleHint => '會議標題';

  @override
  String get meetingUntitledTitle => '未命名會議';

  @override
  String get meetingAccountUnavailable => '此會議的電子郵件帳戶無法使用。';

  @override
  String get meetingAllDayLabel => '全日';

  @override
  String get calendarTimeZoneSetting => '日曆時區';

  @override
  String get calendarUseDeviceTimeZone => '使用裝置時區';

  @override
  String get calendarTimeZoneInvalidSlot => '所選時區中不存在此時間。';

  @override
  String get meetingTimeZoneLabel => '時區';

  @override
  String get meetingTimeZoneSearchHint => '搜尋城市或時區';

  @override
  String get meetingLocationMissing => '未有新增地點';

  @override
  String get meetingOpenLink => '開啟會議連結';

  @override
  String get meetingLocationFieldLabel => '地點';

  @override
  String get meetingUrlFieldLabel => '會議連結';

  @override
  String get meetingDescriptionFieldLabel => '說明';

  @override
  String get meetingTypeTask => '工作';

  @override
  String get meetingTypeMeeting => '會議';

  @override
  String get meetingConvertAction => '從此項目建立會議';

  @override
  String get meetingScheduleAgain => '再次安排';

  @override
  String get meetingScheduleAgainInvalid => '所選日期的該時間不可用。請選擇其他日期。';

  @override
  String get meetingEditAction => '編輯會議';

  @override
  String get meetingRelayWarning => '此電郵由其他寄件者轉寄。回覆身分來自日曆回覆內容。';

  @override
  String meetingExternalMailboxUnavailable(String mailbox) {
    return '此裝置無法執行 $mailbox 的會議操作。';
  }

  @override
  String meetingReplyAccepted(String address) {
    return '$address 已接受';
  }

  @override
  String meetingReplyTentative(String address) {
    return '$address 可能出席';
  }

  @override
  String meetingReplyDeclined(String address) {
    return '$address 已拒絕';
  }

  @override
  String meetingOrganizerLabel(String address) {
    return '主辦者：$address';
  }

  @override
  String meetingLocationLabel(String location) {
    return '地點：$location';
  }

  @override
  String get meetingAcceptAction => '接受';

  @override
  String get meetingRespondAction => '傳送回覆';

  @override
  String get meetingTentativeAction => '暫定';

  @override
  String get meetingDeclineAction => '拒絕';

  @override
  String get meetingStatusDraft => '草稿';

  @override
  String get meetingStatusScheduled => '已排程';

  @override
  String get meetingStatusPast => '已結束';

  @override
  String get meetingStatusNeedsAction => '需要回覆';

  @override
  String get meetingStatusAccepted => '已接受';

  @override
  String get meetingStatusTentative => '暫定';

  @override
  String get meetingStatusDeclined => '已拒絕';

  @override
  String get meetingStatusCancelled => '已取消';

  @override
  String get meetingStatusInvalid => '無效邀請';

  @override
  String meetingResponseSubject(String title) {
    return '回覆：$title';
  }

  @override
  String meetingResponseAcceptedBody(String title) {
    return '已接受：$title';
  }

  @override
  String meetingResponseTentativeBody(String title) {
    return '暫定接受：$title';
  }

  @override
  String meetingResponseDeclinedBody(String title) {
    return '已拒絕：$title';
  }

  @override
  String get meetingSendFailed => '部分會議電郵無法傳送。請檢查收件人並重試。';

  @override
  String meetingSubjectTooLong(int max, String unit) {
    return '會議電郵主旨不可超過 $max $unit。請縮短會議標題後重試。';
  }

  @override
  String meetingInvitationTooLarge(int max, String unit) {
    return '會議邀請過大（最多 $max $unit）。請縮短詳細內容後重試。';
  }

  @override
  String get meetingInvitationUnsupported => '無法安全處理此邀請。';

  @override
  String get meetingUnavailable => '此會議已無法使用。';

  @override
  String get meetingViewOriginalEmail => '查看原始電郵';

  @override
  String get meetingOriginalEmailTitle => '原始電郵';

  @override
  String get meetingViewInChat => '在聊天中查看';

  @override
  String get meetingSourceUnavailable => '原始會議訊息無法使用。';

  @override
  String get meetingEmailAwaitingSend => '正在等待電郵傳送確認。';

  @override
  String get meetingInvitationsUseEmail => '邀請透過電郵傳送。';

  @override
  String get meetingSendInvitationAction => '傳送邀請';

  @override
  String meetingRequestSubject(String title) {
    return '邀請：$title';
  }

  @override
  String get meetingRequestComposerSubtitle => '透過電子郵件傳送會議請求。';

  @override
  String get meetingEmailActionSubtitle => '將向所選來賓傳送取消郵件。';

  @override
  String get meetingEmailMessageLabel => '電子郵件內容';

  @override
  String get meetingRemovedRecipientsLabel => '已移除的參加者';

  @override
  String get meetingRequestSent => '會議電郵已提交傳送。';

  @override
  String get meetingDetailsTitle => '會議詳情';

  @override
  String meetingAttendeesLabel(String addresses) {
    return '參加者：$addresses';
  }

  @override
  String get meetingSendUpdateAction => '傳送更新';

  @override
  String get meetingCancelAction => '取消會議';

  @override
  String meetingUpdateSubject(String title) {
    return '已更新：$title';
  }

  @override
  String meetingUpdateBody(String title) {
    return '會議已更新：$title';
  }

  @override
  String get meetingRescheduleTitle => '重新安排會議？';

  @override
  String meetingRescheduleMessage(String title) {
    return '這將更新 $title，並向下方顯示的每位來賓發送電子郵件。';
  }

  @override
  String get meetingRescheduleCurrentTime => '目前時間';

  @override
  String get meetingRescheduleNewTime => '新時間';

  @override
  String get meetingRescheduleAction => '重新安排';

  @override
  String meetingCancelSubject(String title) {
    return '已取消：$title';
  }

  @override
  String meetingCancelBody(String title) {
    return '會議已取消：$title';
  }

  @override
  String get meetingScheduleRequired => '請先安排該項目，再傳送會議邀請。';

  @override
  String get calendarMethodPublish => '發佈';

  @override
  String get calendarMethodRequest => '請求';

  @override
  String get calendarMethodReply => '回覆';

  @override
  String get calendarMethodCancel => '取消';

  @override
  String get calendarMethodAdd => '加入';

  @override
  String get calendarMethodRefresh => '重新整理';

  @override
  String get calendarMethodCounter => '反提議';

  @override
  String get calendarMethodDeclineCounter => '拒絕反提議';

  @override
  String get calendarIcsDiagnosticsTitle => 'ICS 診斷';

  @override
  String get calendarIcsDiagnosticsMetadataTitle => '元資料';

  @override
  String get calendarIcsDiagnosticsRawPropertiesTitle => '原始屬性';

  @override
  String get calendarIcsDiagnosticsRawComponentsTitle => '原始元件';

  @override
  String get calendarIcsDiagnosticsNotSetLabel => '未設定';

  @override
  String get calendarIcsDiagnosticsParametersLabel => '參數';

  @override
  String get calendarIcsDiagnosticsComponentPropertiesLabel => '屬性';

  @override
  String get calendarIcsDiagnosticsComponentChildrenLabel => '子元件';

  @override
  String get calendarIcsDiagnosticsPropertyFallbackLabel => '屬性';

  @override
  String get calendarIcsDiagnosticsComponentFallbackLabel => '元件';

  @override
  String get calendarIcsDiagnosticsParameterFallbackLabel => '參數';

  @override
  String calendarIcsDiagnosticsPropertyCount(int count) {
    return '$count 個屬性';
  }

  @override
  String calendarIcsDiagnosticsSubcomponentCount(int count) {
    return '$count 個子元件';
  }

  @override
  String get calendarRecurrenceFrequencyNever => '永不';

  @override
  String get calendarRecurrenceFrequencyDaily => '每日';

  @override
  String get calendarRecurrenceFrequencyWeekdays => '工作日';

  @override
  String get calendarRecurrenceFrequencyWeekly => '每週';

  @override
  String get calendarRecurrenceFrequencyMonthly => '每月';

  @override
  String get calendarRecurrenceFrequencyYearly => '每年';

  @override
  String get calendarRecurrenceIntervalDays => '日';

  @override
  String get calendarRecurrenceIntervalWeeks => '週';

  @override
  String get calendarRecurrenceIntervalMonths => '個月';

  @override
  String get calendarRecurrenceIntervalYears => '年';

  @override
  String get calendarRecurrenceIntervalTimes => '次';

  @override
  String get calendarRecurrenceRepeatEveryLabel => '每隔';

  @override
  String get calendarRecurrenceAdvancedRulesLabel => '進階規則';

  @override
  String get calendarRecurrenceAdvancedAppliedLabel => '已套用進階規則';

  @override
  String get calendarRecurrenceAdvancedActiveLabel => '已啟用';

  @override
  String get calendarRecurrenceWeekdayRulesLabel => '星期規則';

  @override
  String get calendarRecurrenceWeekdayRulesHelper => '加入類似每週一或第 1 個週五的規則。';

  @override
  String get calendarRecurrenceMonthsLabel => '月份';

  @override
  String get calendarRecurrenceMonthDaysLabel => '每月日期';

  @override
  String get calendarRecurrenceMonthDaysHint => '例如 1, 15, -1';

  @override
  String get calendarRecurrenceYearDaysLabel => '每年日期';

  @override
  String get calendarRecurrenceYearDaysHint => '例如 1, 120, -1';

  @override
  String get calendarRecurrenceWeekNumbersLabel => '週數';

  @override
  String get calendarRecurrenceWeekNumbersHint => '例如 1, 20, -1';

  @override
  String get calendarRecurrenceSetPositionsLabel => '位置';

  @override
  String get calendarRecurrenceSetPositionsHint => '例如 1, -1';

  @override
  String get calendarRecurrenceAdditionalDatesLabel => '額外日期';

  @override
  String get calendarRecurrenceAdditionalDatesHint => '選擇要加入的日期';

  @override
  String get calendarRecurrenceExcludedDatesLabel => '排除日期';

  @override
  String get calendarRecurrenceExcludedDatesHint => '選擇要排除的日期';

  @override
  String get calendarRecurrenceTimeFiltersLabel => '時間篩選';

  @override
  String get calendarRecurrenceHoursLabel => '小時';

  @override
  String get calendarRecurrenceMinutesLabel => '分鐘';

  @override
  String get calendarRecurrenceSecondsLabel => '秒';

  @override
  String get calendarRecurrenceEndHeaderLabel => '結束';

  @override
  String get calendarRecurrenceEndModeNever => '永不';

  @override
  String get calendarRecurrenceEndModeUntil => '指定日期';

  @override
  String get calendarRecurrenceEndModeCount => '重複 N 次後';

  @override
  String get calendarRecurrenceOccurrences => '次';

  @override
  String calendarRecurrenceApproxOccurrences(int count) {
    return '約 $count 次';
  }

  @override
  String calendarRecurrenceEndsOn(String date) {
    return '結束於 $date';
  }

  @override
  String get calendarRecurrenceOrdinalEvery => '每個';

  @override
  String get calendarRecurrenceOrdinalFirst => '第 1 個';

  @override
  String get calendarRecurrenceOrdinalSecond => '第 2 個';

  @override
  String get calendarRecurrenceOrdinalThird => '第 3 個';

  @override
  String get calendarRecurrenceOrdinalFourth => '第 4 個';

  @override
  String get calendarRecurrenceOrdinalFifth => '第 5 個';

  @override
  String get calendarRecurrenceOrdinalLast => '最後一個';

  @override
  String get calendarRecurrenceOrdinalSecondLast => '倒數第 2 個';

  @override
  String get calendarRecurrenceOrdinalThirdLast => '倒數第 3 個';

  @override
  String get calendarRecurrenceOrdinalFourthLast => '倒數第 4 個';

  @override
  String get calendarRecurrenceOrdinalFifthLast => '倒數第 5 個';

  @override
  String get serviceAdvisoryIncidentTitle => 'axi.im 服務事故';

  @override
  String get serviceAdvisoryMaintenanceTitle => 'axi.im 計劃維護';

  @override
  String get serviceAdvisoryIncidentLabel => '服務事故';

  @override
  String get serviceAdvisoryMaintenanceLabel => '計劃維護';

  @override
  String serviceAdvisoryKindTiming(String kind, String timing) {
    return '$kind · $timing';
  }

  @override
  String serviceAdvisoryScheduledFor(String time) {
    return '計劃於 $time';
  }

  @override
  String serviceAdvisoryActiveUntil(String time) {
    return '持續至 $time';
  }

  @override
  String serviceAdvisoryActiveSince(String time) {
    return '開始於 $time';
  }

  @override
  String serviceAdvisoryUpdated(String time) {
    return '更新於 $time';
  }

  @override
  String get serviceAdvisoryViewStatus => '查看狀態';

  @override
  String get serviceAdvisoryDismiss => '關閉狀態通知';

  @override
  String get linkedXmppAccountsTitle => '已連結的 XMPP 帳戶';

  @override
  String get linkedXmppAccountsDescription => '透過你的其他 XMPP 帳戶收發私聊訊息。';

  @override
  String get linkedXmppAccountsReplyNotice =>
      '選擇其他帳戶會開啟該帳戶與此聯絡人的獨立聊天。目前聊天會保留原有帳戶和歷史記錄。';

  @override
  String get linkedXmppAccountsDeviceNotice => '請在每部使用的裝置上分別連接每個帳戶。';

  @override
  String get linkedXmppLoadOlderConversations => '載入較早的對話';

  @override
  String get linkedXmppLoadOlderConversationsDescription =>
      '包括你以前傳送及接收的私人訊息。不會下載附件。';

  @override
  String get linkedXmppOlderConversationsExhausted => '已載入所有可用的連結記錄。';

  @override
  String get linkedXmppAccountsEmpty => '沒有已連結的 XMPP 帳戶。';

  @override
  String get linkedXmppAddAccount => '連結 XMPP 帳戶';

  @override
  String get linkedXmppEditAccount => '連結帳戶設定';

  @override
  String get linkedXmppAccountJidLabel => 'JID';

  @override
  String get linkedXmppPasswordOptionalHint => '密碼（留空以保留現有密碼）';

  @override
  String get linkedXmppRememberPasswordLabel => '在此裝置上記住該密碼';

  @override
  String get linkedXmppRememberPasswordDescription =>
      '如果關閉此選項，登出或重新啟動 Axichat 後需要再次輸入密碼。';

  @override
  String get linkedXmppSessionOnlyPasswordDescription =>
      '你未選擇記住主帳戶，因此此密碼僅保留至你登出或重新啟動 Axichat。';

  @override
  String get linkedXmppCredentialStorageError =>
      'Axichat 無法安全地存取、儲存或移除已連結的 XMPP 密碼。請先檢查此裝置的安全儲存空間，然後再繼續。';

  @override
  String get linkedXmppAdvancedOptions => '進階伺服器選項';

  @override
  String get linkedXmppHostPlaceholder => 'XMPP 主機（選填）';

  @override
  String get linkedXmppEndpointSecurityLabel => '連線安全';

  @override
  String get linkedXmppStartTlsLabel => 'STARTTLS';

  @override
  String get linkedXmppDirectTlsLabel => '直接 TLS';

  @override
  String get linkedXmppDiscoveryDescription => '將伺服器欄位留空以使用帳戶網域的 DNS 設定。';

  @override
  String get mucRoomBookmarkPending => '聊天室書籤等待同步';

  @override
  String get draftSyncProtectedContent => '為保護對話，保留在此裝置上';

  @override
  String get contactsSortAlphabetical => '按字母排序';

  @override
  String get contactsSortRecentlyAdded => '最近新增';

  @override
  String get contactsSortRecentlyMessaged => '最近傳過訊息';

  @override
  String get contactsSaveDestination => '儲存到';

  @override
  String get rosterRejectionUnconfirmed => '無法確認拒絕操作，請再試一次。';

  @override
  String get contactsChooseRoster => '選擇聯絡人列表';

  @override
  String get contactsRoomNotAllowed => '群組聊天無法加為聯絡人。';

  @override
  String contactsRosterNameMismatch(String name) {
    return '伺服器儲存的姓名是「$name」。繼續以保留此姓名並要求查看線上狀態。';
  }

  @override
  String get contactsRosterNameMissing => '伺服器儲存的聯絡人沒有姓名。繼續以要求查看線上狀態。';

  @override
  String get contactsRosterAddIncomplete => '已儲存聯絡人。請再試一次以完成線上狀態訂閱要求。';

  @override
  String contactsAlreadyInRoster(String account) {
    return '已在 $account 的 XMPP 聯絡人名單中。';
  }

  @override
  String get linkedXmppEnableAccount => '啟用';

  @override
  String get linkedXmppDisableAccount => '停用帳戶';

  @override
  String get linkedXmppStatusDisabled => '已停用';

  @override
  String get linkedXmppStatusPaused => '已在背景暫停';

  @override
  String get linkedXmppStatusNeedsPassword => '需要密碼';

  @override
  String get linkedXmppStatusEncryptionUnavailable => '已連線；OMEMO 無法使用';

  @override
  String get linkedAccountCheckInternet => '請檢查互聯網連線後再試。';

  @override
  String get linkedAccountReconnectPassword => '請輸入密碼以重新連線。';

  @override
  String get linkedXmppStatusConnectionFailed => '連線失敗';

  @override
  String get linkedXmppMamUnsupportedError =>
      '無法匯入封存，因為此帳戶的伺服器不支援 XMPP 訊息封存（XEP-0313）。';

  @override
  String get linkedXmppRemoveTitle => '移除連結帳戶？';

  @override
  String linkedXmppRemoveMessage(String account) {
    return 'Axichat 將停止連線到 $account。已匯入的訊息會保留在記錄中。';
  }

  @override
  String get linkedXmppRemoveDeviceWarning =>
      '此帳戶已從 Axichat 移除，但無法從外部伺服器移除其 OMEMO 裝置。如果再次連結此帳戶，Axichat 會重用該裝置，並在下次移除此帳戶時再次嘗試移除該裝置。';

  @override
  String get linkedXmppPrincipalAccountError => '請連結主 Axichat 帳戶以外的帳戶。';

  @override
  String get linkedAxiImAccountError => '無法連結 @axi.im 帳戶。';

  @override
  String get linkedXmppPortError => '請輸入 1 至 65535 之間的連接埠。';

  @override
  String get linkedXmppServerFieldsError => '請同時輸入 XMPP 主機和連接埠，或將兩者都留空。';

  @override
  String get chatEncryptionTitle => '訊息加密';

  @override
  String get chatEncryptionOmemoOption => 'OMEMO';

  @override
  String get chatEncryptionPlaintextOption => '純文字';

  @override
  String get chatPlaintextConfirmation => '此對話中的新訊息將不使用端對端加密傳送。';

  @override
  String get chatEncryptionDescription =>
      'OMEMO 會加密訊息內容和檔案，但新裝置可能無法解密較舊的封存訊息。傳送回應或邀請需要相容的裝置。伺服器仍可看見輸入狀態、送達和已讀回條，以及路由中繼資料。';

  @override
  String get chatEncryptionEnableAction => '加密訊息';

  @override
  String get chatEncryptionDisableAction => '關閉加密';

  @override
  String get chatEncryptionLearnMore => '了解更多';

  @override
  String get chatEncryptionShowLess => '收起';

  @override
  String get chatEncryptionNotForDeviceExplanation =>
      '此訊息是為其他裝置加密的。在新裝置上登入後，較舊的訊息出現這種情況是正常的。接收過該訊息的裝置可能仍能顯示它。修復或關閉加密都無法解密此訊息。';

  @override
  String get chatEncryptionMissingKeyExplanation =>
      '此裝置沒有讀取這則訊息所需的金鑰。修復無法重新產生該金鑰。接收過這則訊息的其他裝置可能仍保留可讀的副本。';

  @override
  String get chatEncryptionMissingSessionExplanation =>
      '此裝置沒有讀取這則訊息所需的加密工作階段。重新安裝應用程式或重設加密後可能出現這種情況。接收過這則訊息的其他裝置可能仍保留可讀的副本。';

  @override
  String get chatEncryptionRepairExplanation =>
      '與傳送裝置的加密工作階段無法處理此訊息。修復會為後續訊息建立新的工作階段，但不保證能復原此訊息。傳送者可能需要重新傳送。';

  @override
  String get chatEncryptionRecipientExplanation =>
      '此聯絡人目前沒有可用的相容加密裝置。對方可能需要開啟支援舊版 OMEMO 的客戶端。請在其裝置可用後重試。關閉加密只會影響後續傳送，不會重新傳送此訊息。';

  @override
  String get chatEncryptionRecipientKeyExplanation =>
      'Axichat 無法取得此聯絡人裝置的可用加密金鑰。對方的客戶端或伺服器可能暫時無法使用。請在重新連線後，或聯絡人開啟客戶端後重試。';

  @override
  String get chatEncryptionOwnDeviceExplanation =>
      'Axichat 無法將此裝置的加密金鑰發佈到你的伺服器。聯絡人需要這些金鑰才能向你傳送加密訊息。請重新連線後重試。';

  @override
  String get chatComposerEncryptedMessageHint => '傳送加密訊息';

  @override
  String get chatComposerPlaintextMessageHint => '傳送純文字訊息';

  @override
  String chatReceivedThroughLabel(String address) {
    return '透過 $address 接收';
  }

  @override
  String chatSendingFromLabel(String address) {
    return '從 $address 傳送';
  }

  @override
  String get chatMessageDetailsReceivedThroughLabel => '接收自';

  @override
  String get chatMessageDetailsSendingFromLabel => '傳送自';

  @override
  String get chatsAllAccounts => '所有帳戶';

  @override
  String get chatsFilterAccounts => '按帳戶篩選';

  @override
  String chatsAccountLabel(String address) {
    return '帳戶：$address';
  }

  @override
  String get chatExternalMailboxAuthenticationRequired =>
      '請在「設定」中重新連接此郵箱以使用它傳送郵件，或改用主帳戶繼續。';

  @override
  String get chatExternalMailboxUnavailable => '此裝置上無法使用此郵箱。你可以透過主帳戶繼續。';

  @override
  String get chatLinkedContinueFailed => '無法開啟主帳戶的聊天。你的訊息已保留在此處，請重試。';

  @override
  String chatLinkedContinueAs(String address) {
    return '以 $address 繼續';
  }

  @override
  String get chatLinkedContinueDescription =>
      '開啟主帳戶與此聯絡人的獨立聊天。目前聊天會保留原有帳戶和歷史記錄。';

  @override
  String get chatLinkedRelatedHistory => '連結帳戶的聊天記錄';

  @override
  String get chatLinkedViewHistory => '查看對話';

  @override
  String get chatHistoryImage => '圖片';

  @override
  String get chatHistoryVideo => '影片';

  @override
  String get chatHistoryFile => '檔案';

  @override
  String chatLinkedUnread(int count) {
    return '$count 則未讀的已連結訊息';
  }

  @override
  String get omemoFallbackBody => '我向你傳送了一則 OMEMO 加密訊息，但你的用戶端不支援。';

  @override
  String get commonWorking => '處理中';

  @override
  String get composerPendingRecipientRequired => '請先新增或清除待確認的收件者，再繼續。';

  @override
  String get chatsUnreadOnly => '只顯示未讀';

  @override
  String get chatsUnreadFilteredEmpty => '沒有符合這些篩選條件的未讀對話';

  @override
  String get focusRegionNavigation => '導覽';

  @override
  String get focusRegionList => '目前清單';

  @override
  String get focusRegionComposer => '訊息編輯器';

  @override
  String get calendarMonthViewAllEvents => '檢視所有活動';

  @override
  String calendarMonthDateSummary(
    String date,
    int eventCount,
    int meetingCount,
  ) {
    return '$date：$eventCount 個活動，$meetingCount 場會議';
  }

  @override
  String get chatHistoryFirstUnread => '首則未讀';

  @override
  String get chatHistoryLatest => '最新';

  @override
  String get chatHistoryLoadOlder => '載入較早的訊息';

  @override
  String get chatHistoryWrite => '撰寫訊息';

  @override
  String get chatHistoryEnterMessage => '閱讀訊息';

  @override
  String get chatHistoryReturnToMessage => '返回訊息';

  @override
  String get chatHistoryTargetUnavailable => '此訊息已無法使用。';

  @override
  String contactsRequestsAction(int count) {
    return 'XMPP 聯絡人邀請（$count）';
  }

  @override
  String get contactsRequestsTitle => 'XMPP 聯絡人邀請';

  @override
  String get rosterAcceptRequest => '接受';

  @override
  String get rosterRejectRequest => '拒絕';

  @override
  String rosterAcceptRequestLabel(String jid) {
    return '接受 $jid 的聯絡人請求';
  }

  @override
  String rosterRejectRequestLabel(String jid) {
    return '拒絕 $jid 的聯絡人請求';
  }

  @override
  String calendarScheduleTaskSummary(
    String title,
    String date,
    String timeRange,
    String status,
  ) {
    return '任務：$title，$date，$timeRange，$status';
  }

  @override
  String calendarScheduleMeetingSummary(
    String title,
    String date,
    String timeRange,
  ) {
    return '會議：$title，$date，$timeRange';
  }

  @override
  String calendarScheduleDayEventSummary(String title, String date) {
    return '全天活動：$title，$date';
  }

  @override
  String calendarScheduleAllDayMeetingSummary(String title, String date) {
    return '全天會議：$title，$date';
  }

  @override
  String get commonPlay => '播放';

  @override
  String get commonPause => '暫停';

  @override
  String get authShowPassword => '顯示密碼';

  @override
  String get authHidePassword => '隱藏密碼';

  @override
  String get debugDeleteStoredCredentials => '刪除已儲存的登入資料';

  @override
  String calendarRemoveFromPathLabel(String name) {
    return '從$name移除';
  }

  @override
  String get keyboardHelpFocus =>
      'Tab 和 Shift+Tab 在控制項之間移動。F6 和 Shift+F6 在應用程式區域之間移動。';

  @override
  String get keyboardHelpCollections =>
      '在清單和選單中使用方向鍵及 Home/End。Tab 離開清單。Enter 或空白鍵啟用操作。';

  @override
  String get keyboardHelpReading =>
      '在訊息記錄中，Enter 開啟訊息內容。Escape 或「返回訊息」回到摘要。文字欄位保留常用的編輯按鍵。';

  @override
  String get keyboardHelpSurfaces =>
      'Escape 關閉最內層的選單或對話框，並返回開啟它的控制項。也可以使用「返回」和「關閉」。';

  @override
  String get keyboardHelpRecipients =>
      '使用 Enter、建議項目或「加入」確認收件人。Tab 不會加入收件人。傳送前，請確認或清除尚未提交的收件人文字。';

  @override
  String get emailHtmlPreparing => '正在準備訊息…';

  @override
  String get emailHtmlPreparationFailed => '無法準備訊息。請重試。';

  @override
  String get emailHtmlBudgetExceeded => '此訊息過大或過於複雜，無法完整顯示。';

  @override
  String get emailHtmlRowHeader => '列標題';

  @override
  String get recoveryCopySecret => '複製驗證器密鑰';

  @override
  String get recoveryCopySetupUri => '複製驗證器設定連結';

  @override
  String get avatarCropLeftLabel => '左側位置（像素）';

  @override
  String get avatarCropTopLabel => '頂部位置（像素）';

  @override
  String get avatarCropSideLabel => '正方形大小（像素）';

  @override
  String get avatarCropApply => '套用裁剪';

  @override
  String get avatarCropReset => '置中裁剪';

  @override
  String get avatarCropInvalid => '請輸入位於圖像邊界內的正方形裁剪範圍。';

  @override
  String get attachmentPdfLoading => '正在載入文件…';

  @override
  String get attachmentPdfOpenFailed => '無法開啟此文件。';

  @override
  String get attachmentPdfPasswordRequired => '請輸入文件密碼。';

  @override
  String get attachmentPdfPasswordIncorrect => '密碼未獲接受。請重試。';

  @override
  String get attachmentPdfPasswordLabel => '文件密碼';

  @override
  String get attachmentPdfUnlock => '解鎖文件';

  @override
  String attachmentPdfPageSummary(int page, int pageCount) {
    return '第 $page 頁，共 $pageCount 頁';
  }

  @override
  String get attachmentPdfPreviousPage => '上一頁';

  @override
  String get attachmentPdfNextPage => '下一頁';

  @override
  String get attachmentPdfShowText => '閱讀頁面文字';

  @override
  String get attachmentPdfShowDocument => '顯示文件';

  @override
  String get attachmentPdfPageLoading => '正在載入頁面文字…';

  @override
  String get attachmentPdfPageFailed => '無法讀取此頁面的文字。';

  @override
  String get attachmentPdfImageOnly => '此頁面沒有可擷取的文字，可能包含圖像或掃描文字。';

  @override
  String get attachmentPdfEmpty => '此文件沒有頁面。';

  @override
  String get attachmentPdfPageLinks => '頁面連結';

  @override
  String attachmentPdfGoToPage(int page) {
    return '前往第 $page 頁';
  }

  @override
  String get attachmentPdfTextTruncated => '僅顯示此頁面的開頭部分。';

  @override
  String get attachmentDownloadVideo => '下載影片';

  @override
  String get attachmentPlayVideo => '播放影片';

  @override
  String get attachmentPauseVideo => '暫停影片';

  @override
  String get avatarApplyColor => '套用顏色';

  @override
  String get avatarColorCodeLabel => '顏色代碼（AARRGGBB）';

  @override
  String get avatarColorCodeInvalid => '請輸入 8 位十六進制數字：透明度、紅、綠、藍。';

  @override
  String get avatarColorPresetAccent => '強調色';

  @override
  String get avatarColorPresetPrimary => '主色';

  @override
  String get avatarColorPresetSecondary => '輔助色';

  @override
  String get avatarColorPresetCard => '卡片';

  @override
  String get avatarColorPresetBackground => '背景';

  @override
  String get avatarColorPresetForeground => '淡化前景色';

  @override
  String get accessibilityMoveUp => '上移';

  @override
  String get accessibilityMoveDown => '下移';

  @override
  String get accessibilityMoveFirst => '移至首位';

  @override
  String get accessibilityMoveLast => '移至末位';

  @override
  String get calendarSidebarWidth => '側邊欄闊度';

  @override
  String get calendarSidebarWidthNarrow => '窄';

  @override
  String get calendarSidebarWidthDefault => '預設';

  @override
  String get calendarSidebarWidthWide => '闊';

  @override
  String get calendarDayEventEditSeries => '編輯系列';

  @override
  String get calendarDayEventSeriesScope => '變更將套用至此系列中的每次重複活動。';

  @override
  String get calendarDayEventSaveSeries => '儲存系列';

  @override
  String get calendarDayEventDeleteSeries => '刪除系列';

  @override
  String get calendarOccurrenceScopeTitle => '將日程變更套用至';

  @override
  String get calendarOccurrenceScopeInstance => '僅此次';

  @override
  String get calendarOccurrenceScopeFuture => '此次及以後';

  @override
  String get calendarOccurrenceSeriesScope =>
      '完成狀態僅適用於此次。標題、描述、地點、優先次序、清單、截止日期、提醒、重複規則及其他詳細資料適用於整個系列。';

  @override
  String get calendarTaskUnavailable => '此任務已不可用。請關閉編輯器，然後重新選取任務。';

  @override
  String get calendarPasteTask => '貼上任務…';

  @override
  String get attachmentZoomIn => '放大';

  @override
  String get attachmentZoomOut => '縮小';

  @override
  String get attachmentFitImage => '配合視窗大小';

  @override
  String get attachmentEnterFullscreen => '進入全螢幕';

  @override
  String get attachmentExitFullscreen => '離開全螢幕';

  @override
  String get attachmentAlreadyZoomedIn => '已放大至最大';

  @override
  String get attachmentAlreadyZoomedOut => '已縮小至最小';

  @override
  String get attachmentImageNavigationHint => '使用方向鍵平移。';

  @override
  String get backgroundMessagingWaitingForNetwork => '等待網絡連線';

  @override
  String get backgroundMessagingPartiallyConnected => '部分訊息帳戶已中斷連線';

  @override
  String get backgroundMessagingActionRequired => '開啟 Axichat 以恢復訊息收發';

  @override
  String get backgroundMessagingReconnecting => '正在重新連線…';

  @override
  String chatsThruAccount(String address) {
    return '經由：$address';
  }

  @override
  String chatsLinkedThrough(String address) {
    return '連結帳戶：$address';
  }

  @override
  String get calendarQuickAddTitle => '快速新增';

  @override
  String get calendarQuickAddMeeting => '快速新增會議';

  @override
  String get profileConnectChatAccounts => '連接現有聊天帳戶';

  @override
  String get profileConnectEmailAccounts => '連接現有電郵帳戶';

  @override
  String get calendarLinkFormatHint => '包含連結協定，例如 https://example.com。';

  @override
  String get calendarLatitudeFormatHint => '十進制度數，−90 至 90。';

  @override
  String get calendarLongitudeFormatHint => '十進制度數，−180 至 180。';

  @override
  String get calendarCoordinatesInvalid => '請輸入兩項座標，數值須在所示範圍內。';

  @override
  String get meetingTimedLabel => '指定時間';

  @override
  String get meetingWhenLabel => '時間';

  @override
  String get meetingWhereLabel => '地點與加入方式';

  @override
  String get meetingLocalAccountLabel => '你的帳戶';

  @override
  String get meetingAttendeesTitle => '參加者';

  @override
  String get meetingYourResponseTitle => '回覆邀請';

  @override
  String get meetingManageTitle => '管理會議';

  @override
  String get meetingInvitationStatusLabel => '邀請狀態';

  @override
  String get meetingDisplayedTimeZoneLabel => '顯示時間的時區';

  @override
  String get meetingInvitationTimeZoneLabel => '邀請時區';

  @override
  String get meetingFloatingTimeLabel => '浮動時間（無時區）';

  @override
  String get meetingPrivateAttendanceHint => '你的出席選擇僅對你可見，不會傳送電郵。';

  @override
  String get meetingOrganizerNotNotified => '已儲存出席選擇，尚未通知主辦人。';

  @override
  String get meetingAttendanceSaveFailed => '無法儲存出席選擇，請重試。';

  @override
  String get meetingAttendanceTitle => '你的出席狀態';

  @override
  String get meetingOrganizerTitle => '主辦人';

  @override
  String get verificationAdvancedTitle => '進階加密';

  @override
  String get verificationCompareDescription =>
      '請當面或透過可信渠道核對指紋，確認相符後才將裝置標記為已驗證。在此驗證某部裝置後，該地址的新指紋都需要你在本機批准。';

  @override
  String get verificationRefresh => '重新整理裝置';

  @override
  String get verificationOwnDevices => '你的裝置';

  @override
  String get verificationContactDevices => '聯絡人的裝置';

  @override
  String get verificationInactiveDevices => '非活躍裝置';

  @override
  String get verificationInactive => '非活躍';

  @override
  String get verificationNeedsReview => '需要檢查';

  @override
  String get verificationAllowed => '已允許，未驗證';

  @override
  String get verificationBlocked => '已封鎖';

  @override
  String get verificationCompromised => '已洩露';

  @override
  String get verificationMarkVerified => '標記為已驗證';

  @override
  String get verificationAllowUnverified => '毋須驗證即可允許';

  @override
  String get verificationBlock => '封鎖裝置';

  @override
  String get verificationRepair => '修復加密';

  @override
  String get verificationKeyUnavailable => '加密金鑰無法使用。請重新整理裝置後再試。';

  @override
  String get verificationReviewNotice => '新的加密裝置需要檢查';

  @override
  String get messageErrorOmemoSessionRepairRequired => '無法解密此訊息。';

  @override
  String get verificationRepairDescription =>
      '修復會重新建立此裝置的加密工作階段，但無法復原從未為此裝置加密的訊息。';

  @override
  String get verificationRepairRequested => '已請求修復';

  @override
  String emailProviderUnavailable(String provider) {
    return '$provider（暫不可用）';
  }

  @override
  String get emailProviderOther => '其他／自訂網域';

  @override
  String get linkedXmppCredentialsRejected => '伺服器拒絕登入。請檢查帳戶地址及密碼。';

  @override
  String get emailPresetMismatch => '請選擇此網域的供應商或選擇自訂網域。';

  @override
  String emailPresetDomainError(String domain, String provider) {
    return '$domain 與 $provider 的預設不符。請更改地址或選擇其他供應商。';
  }

  @override
  String get emailChooseProvider => '選擇電郵服務供應商';

  @override
  String get emailProviderHelpLink => '供應商設定及疑難排解';

  @override
  String get emailProviderGmailHelp =>
      '請啟用兩步驗證並使用應用程式密碼。部分受管理帳戶及進階保護帳戶無法建立應用程式密碼。';

  @override
  String get emailProviderFastmailHelp =>
      '請建立可存取郵件的應用程式密碼。Basic 方案不支援 IMAP/SMTP。';

  @override
  String get emailProviderAppPasswordHelp =>
      '請在供應商的保安設定中為此應用程式建立密碼，並按要求啟用 IMAP。帳戶限制請參閱供應商說明。';

  @override
  String get emailProviderEnableImapHelp =>
      '請啟用 IMAP，並按要求使用應用程式密碼。請參閱供應商指南，確認所在地區的伺服器設定。';

  @override
  String get emailProviderMailComHelp =>
      'IMAP/SMTP 需要 mail.com Premium，並須在郵箱設定中啟用。如帳戶要求，請使用應用程式密碼。';

  @override
  String get emailProviderZohoHelp =>
      '此預設使用 Zoho 美國個人帳戶伺服器。組織帳戶或其他地區請使用手動設定，填寫 Zoho Mail 顯示的伺服器名稱。請啟用 IMAP 並確認方案支援。';

  @override
  String get emailProviderTelekomHelp => '請使用 Telekom 的獨立電郵程式密碼，而非網頁登入密碼。';

  @override
  String get emailProviderPasswordHelp =>
      '請使用供應商指定的憑證。啟用雙重驗證後可能需要應用程式密碼。使用別名或自訂網域時，請確認登入名稱。';

  @override
  String get emailProviderMicrosoftUnsupported =>
      '暫不支援直接連接 Outlook 及 Microsoft 365。你可將收到的郵件轉寄至 axi.im 地址。轉寄不會同步原有郵箱。';

  @override
  String get emailProviderOtherHelp =>
      '請使用支援密碼驗證及 TLS 或 STARTTLS 加密 IMAP/SMTP 的供應商。開啟進階設定，輸入供應商提供的伺服器資料。暫不提供自動偵測。';

  @override
  String get emailSetupPreset => '供應商預設';

  @override
  String get emailSetupManual => '手動設定';

  @override
  String get emailServerSettings => '伺服器設定';

  @override
  String get emailIncomingServer => '收件伺服器（IMAP）';

  @override
  String get emailOutgoingServer => '寄件伺服器（SMTP）';

  @override
  String get emailServerHost => '伺服器主機名稱';

  @override
  String get emailServerPort => '連接埠';

  @override
  String get emailServerUsername => '登入名稱';

  @override
  String get emailSameCredentials => '寄件使用相同的收件密碼';

  @override
  String get emailOutgoingPassword => '寄件密碼';

  @override
  String get emailAccountConfigured => '已設定';

  @override
  String get emailAccountConnecting => '正在連線';

  @override
  String get emailAccountOffline => '未連線';

  @override
  String get emailAccountError => '連線錯誤';

  @override
  String get emailSetupMissingOutgoingPassword => '請在進階設定中輸入寄件密碼。';

  @override
  String get emailSetupInvalidSettings => '請開啟進階設定，檢查兩組伺服器名稱、連接埠、安全模式及登入名稱。';

  @override
  String get emailSetupNetworkError => '無法連接郵件伺服器。請檢查網絡及伺服器設定後重試。';

  @override
  String get emailSetupTimeout => '連線逾時。請檢查互聯網連線及伺服器設定後再試。';

  @override
  String get emailSetupCertificateError => '無法驗證伺服器的安全連線。請向供應商確認伺服器名稱及憑證。';

  @override
  String get emailSetupStorageError => '無法儲存帳戶設定。請檢查可用儲存空間後重試。';

  @override
  String get emailInitializationError => '無法開啟此裝置上的郵件儲存空間。請重新啟動 Axichat 後再試。';

  @override
  String get emailSetupBusy => '另一項帳戶操作仍在進行，請等待完成。';

  @override
  String get emailSetupRecoveryRequired =>
      '帳戶操作仍在進行，結果尚未確定。請等待完成後再更改設定。如問題持續，請重新啟動 Axichat 並檢查帳戶設定。';

  @override
  String get emailAdvancedSettings => '進階設定';

  @override
  String emailProviderNotConnected(String provider, String address) {
    return '無法為 $address 連接 $provider。';
  }

  @override
  String emailProviderConnectionError(String provider, String address) {
    return '$address 連接 $provider 時出現問題。';
  }

  @override
  String emailProviderSignInRequired(String provider, String address) {
    return '請在郵件帳戶設定中為 $address 重新登入 $provider。';
  }

  @override
  String emailAccountFailure(String provider, String address, String message) {
    return '$provider（$address）：$message';
  }

  @override
  String get shareIntentTextTooLong => '分享的文字過長。請選取較少文字後重新分享。';

  @override
  String get shareIntentInvalidText => '分享的文字含有不支援的字元。請從原本的應用程式重新分享。';

  @override
  String shareIntentTooManyAttachments(int count) {
    return '每次最多可分享 $count 個附件。請選取較少檔案後再試。';
  }

  @override
  String get shareIntentAttachmentUnavailable =>
      '無法讀取一個或多個分享的附件。請從原本的應用程式重新分享這些檔案。';

  @override
  String get shareIntentPreparationFailed => '無法開啟分享的內容。請嘗試從原本的應用程式重新分享。';

  @override
  String get designPreviewTitle => '設計預覽';

  @override
  String get designPreviewDescription => '在此裝置上比較優化後的介面與目前的設計。';

  @override
  String get designPreviewRefined => '優化介面';

  @override
  String get chatAddSubject => '新增主旨';

  @override
  String get chatHideSubject => '隱藏主旨';

  @override
  String get recoverySendCodeAction => '傳送復原驗證碼';

  @override
  String get recoveryVerifyCodeAction => '驗證驗證碼';

  @override
  String get recoveryResetPasswordAction => '重設密碼';

  @override
  String get attachmentVideoBack => '後退 10 秒';

  @override
  String get attachmentVideoForward => '前進 10 秒';

  @override
  String draftAttachmentCount(int count) {
    return '$count 個附件';
  }

  @override
  String get toastExpand => '展開通知';

  @override
  String get toastCollapse => '收起通知';

  @override
  String toastStackPosition(int position, int count) {
    return '第 $position 則，共 $count 則';
  }

  @override
  String messageErrorOmemoTooManyDevices(int limit) {
    return '某個帳戶列出的加密裝置超過了 $limit 部，因此已停止加密。帳戶擁有者需要先移除不再使用的裝置，然後再重試。';
  }

  @override
  String get messageErrorOmemoPreparationTimedOut => '加密設定逾時。請重試。';

  @override
  String get notificationsPermissionDescription => '允許在此裝置上顯示訊息通知。';

  @override
  String get notificationsRestartAcknowledgement => '知道了';

  @override
  String get meetingRequestResponsesDescription => '無論是否勾選，都會傳送邀請。';

  @override
  String get settingsAttachmentDownloadDefaultsDescription =>
      '以下是附件下載的預設偏好設定。每個聊天可以使用不同設定。';

  @override
  String get attachmentCalendarShowSource => '顯示日曆原始檔（.ics）';

  @override
  String get attachmentCalendarHideSource => '隱藏日曆原始檔';

  @override
  String get accountWebsitePlansAction => '查看方案';

  @override
  String get accountWebsiteBillingAction => '在網站上管理訂閱';

  @override
  String get settingsAllowOfflineAccess => '允許離線登入';

  @override
  String get settingsAllowOfflineAccessDescription => '僅在您信任的裝置上允許離線登入。';

  @override
  String get settingsOfflineAccessRequiresRememberMe => '需要啟用「記住我」。';

  @override
  String get settingsOfflineAccessUnavailable => '此裝置無法使用已儲存的登入資料。';

  @override
  String get chatsFavoriteAdded => '已加入收藏';

  @override
  String get chatsFavoriteRemoved => '已從收藏中移除';

  @override
  String meetingInvitationTimeLabel(String time, String zone) {
    return '邀請時間：$time（$zone）';
  }

  @override
  String get unknownSenderTitle => '未知寄件人';

  @override
  String get messageRequestsTitle => '未知寄件者';

  @override
  String get messageRequestsEmpty => '沒有未知寄件者';

  @override
  String get messageRequestMoveToRequests => '移至未知寄件者';

  @override
  String get messageRequestUpdateFailed => '無法更新此訊息請求。';

  @override
  String get settingsUnknownSendersChats => '在收件箱中顯示未知寄件者';

  @override
  String settingsUnknownSendersChatsDescription(String destination) {
    return '關閉後，請在$destination查看訊息。';
  }

  @override
  String messageRequestsWithCount(int count) {
    return '未知寄件者（$count）';
  }

  @override
  String get providerSpamNotSpam => '不是垃圾郵件';

  @override
  String get providerSpamPreview => '閱讀訊息';

  @override
  String get providerSpamHide => '隱藏訊息';

  @override
  String get providerSpamMoveQueued => '移動已排隊，等待郵箱同步。';

  @override
  String get providerSpamMoveFailed => '郵箱同步期間未能完成移動，仍在排隊。';

  @override
  String get providerSpamMoveUnavailable => '此郵件或垃圾郵件資料夾暫時無法使用。請在設定中重新連接信箱後重試。';

  @override
  String get providerSpamMoveToSpam => '垃圾郵件';

  @override
  String get spamSourceAxichat => '在 Axichat 中標記為垃圾郵件';

  @override
  String get spamSourceProvider => '位於郵件服務商的垃圾郵件資料夾';

  @override
  String get hostedAccessAllowed => '已啟用外部郵箱傳送';

  @override
  String get hostedAccessIncluded => '外部傳送免費提供';

  @override
  String get hostedAccessRestricted => '此帳戶無法使用外部郵箱傳送';

  @override
  String get hostedAccessUnknown => '傳送權限尚未確認';

  @override
  String get hostedAccessSelfHosted => '已啟用所有客戶端功能';

  @override
  String get hostedAccessRefresh => '重新整理權限';

  @override
  String get hostedAccessCredentialsRequired =>
      '請輸入 axi.im 帳戶密碼以檢查傳送權限。無需輸入外部郵箱服務商的密碼。';

  @override
  String get hostedAccessAuthenticationFailed => '帳戶密碼未被接受。你的聊天工作階段仍保持登入。';

  @override
  String get hostedAccessInvalidResponse => '帳單回應無效，無法檢查傳送權限。請嘗試再次重新整理。';

  @override
  String get hostedAccessBillingUnavailable => 'Axichat 伺服器目前無法檢查傳送權限。';

  @override
  String get hostedAccessRateLimited => '權限檢查次數過多。請稍後再重新整理。';

  @override
  String get hostedAccessTemporaryFailure => '無法檢查傳送權限。連線至 Axichat 後請重試。';

  @override
  String get hostedAccessSyncPending => '計費服務商尚未完成此帳戶的更新。我們將稍後重新檢查。';

  @override
  String get hostedAccessMailPassword => 'axi.im 郵箱密碼';

  @override
  String get hostedAccessXmppPassword => 'axi.im 聊天密碼（僅在不同的情況下填寫）';

  @override
  String get chatActionReplyAll => '回覆所有人';

  @override
  String get chatReplyAllUnavailable => '無法讀取回覆收件者。請在原始郵件可用後重試。';

  @override
  String get hostedAccountDeletionSubscriptionNotice =>
      '刪除 Axichat 帳戶不會取消獨立的 Stripe 訂閱。請在網站上另外管理該訂閱。即使計費服務無法使用，也可以刪除帳戶。';

  @override
  String get unknownSendersViewAll => '查看全部';

  @override
  String get unknownSendersDescription => '將對話移至收件箱前先查看內容。';

  @override
  String get searchNoMatches => '找不到結果。';

  @override
  String get chatMarkSenderSpam => '將寄件者標示為垃圾郵件';

  @override
  String get unknownSenderPrivacy => '移至收件箱或回覆即可接受。你的私隱設定仍然適用。';

  @override
  String get emailReaderContentUnavailable =>
      '此裝置無法取得原始郵件。請重新連接此信箱，或在郵件服務供應商處開啟郵件。';

  @override
  String get emailReaderDownloadRequired => '下載郵件以閱讀內容。';

  @override
  String get searchClear => '清除搜尋';

  @override
  String get checkSendingAccess => '檢查郵件傳送';

  @override
  String get manageSendingAccess => '郵件傳送';

  @override
  String get unknownSenderReplyNotice => '回覆亦會將此對話移至收件箱。';

  @override
  String get spamNotSpamAxichat => '在 Axichat 中取消垃圾郵件標記';

  @override
  String get spamRestoreAxichatDescription => '不再為主要帳號過濾此寄件者。服務商的垃圾郵件資料夾維持不變。';

  @override
  String get spamFilterSenderDescription =>
      '在 Axichat 中為你的主要帳戶篩選此寄件者，不會更改服務供應商資料夾。';

  @override
  String get commonActionInProgress => '請等待目前的操作完成。';

  @override
  String get commonActionUnavailable => '此操作暫時無法使用。';

  @override
  String get chatNavigationFailed => '無法切換對話，請再試一次。';

  @override
  String get emailAddressedTo => '收件地址';

  @override
  String emailAddressedToValue(String address) {
    return '收件地址：$address';
  }

  @override
  String get emailRecipientSearchPlaceholder => '電郵地址或 +標籤';

  @override
  String emailRecipientFindExact(String address) {
    return '尋找寄往 $address 的郵件';
  }

  @override
  String get emailRecipientNoSuggestions => '已下載的郵件中沒有符合的地址。請輸入完整電郵地址以搜尋。';

  @override
  String get emailRecipientRules => '規則';

  @override
  String get emailRecipientRuleCreate => '建立資料夾規則…';

  @override
  String get emailRecipientRuleEdit => '編輯資料夾規則';

  @override
  String get emailRecipientRuleScope => '符合規則的來信會顯示在此資料夾中，並保留在原對話中。';

  @override
  String get emailRecipientRulesEmpty => '尚無資料夾規則。';

  @override
  String emailRecipientRuleDestination(String folder) {
    return '資料夾：$folder';
  }

  @override
  String get emailRecipientRuleDisabled => '已停用';

  @override
  String get emailRecipientMailboxUnavailable => '接收郵箱已不再設定。';

  @override
  String get emailRecipientMailbox => '接收郵箱';

  @override
  String get emailRecipientMailboxChoose => '選擇郵箱';

  @override
  String get emailRecipientExactAddress => '完整收件人電郵地址';

  @override
  String get emailRecipientFolderChoose => '選擇資料夾';

  @override
  String get emailRecipientRuleEnabled => '已啟用';

  @override
  String emailRecipientRuleSummary(String address, String folder) {
    return '在 $folder 中顯示與 $address 相符的電郵。';
  }

  @override
  String get emailRecipientRuleSaveFailed => '無法儲存規則。請檢查地址、接收郵箱及資料夾後再試。';

  @override
  String get emailRecipientFolderUnavailable => '資料夾無法使用';

  @override
  String get emailRecipientFindMessages => '尋找郵件';

  @override
  String get emailRecipientTo => '收件人';

  @override
  String get emailFolderRuleHeader => '比對地址欄位';

  @override
  String get emailRecipientRuleAddress => '收件人或副本';

  @override
  String get emailRecipientCc => '副本';

  @override
  String get folderLoadMore => '載入更多';

  @override
  String get folderLoadMessagesFailed => '無法載入訊息，請重試。';

  @override
  String get chatPinRetention => '釘選訊息保留 31 天';

  @override
  String get draftHistoryLoading => '正在載入較早的草稿…';

  @override
  String get draftHistoryLoadMore => '載入更多草稿';

  @override
  String get draftHistoryRetry => '重試載入較早的草稿';

  @override
  String get draftSentStatusNotSynced => '未能同步傳送狀態';

  @override
  String get folderLoadingMore => '正在載入更多訊息…';

  @override
  String get folderSearchOlder => '搜尋較早的訊息';

  @override
  String get chatMessageNoTextPreview => '沒有文字預覽';

  @override
  String get historyEmailTitle => '電郵歷史';

  @override
  String get historyOlderAvailable => '還有更多歷史記錄';

  @override
  String get historyOlderExhausted => '沒有更早的電郵';

  @override
  String get historyOlderUnknown => '剩餘歷史記錄未知';

  @override
  String get historyCheckingEmail => '正在檢查電郵歷史';

  @override
  String get historyImportingEmail => '正在匯入電郵';

  @override
  String get emailSentAs => '寄件顯示名稱';

  @override
  String get emailRecipientRuleNoMailbox => '請連接電郵帳戶以建立規則。';

  @override
  String get emailRecipientRuleConditions => '填寫一個或兩個欄位。每個已填寫的欄位都必須至少符合一個地址。';

  @override
  String get emailRecipientRuleRequired => '必填';

  @override
  String get emailRecipientRuleAddressHint => '電郵地址或標籤';

  @override
  String get emailRecipientRuleExampleTag => 'shopping';

  @override
  String get emailRecipientRuleExampleAddress => 'alice+shopping@axi.im';

  @override
  String emailRecipientRuleSubaddressHelp(String tag, String example) {
    return '輸入 $tag 或 +$tag 即可配對 $example。';
  }
}
