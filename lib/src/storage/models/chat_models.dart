// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:convert';

import 'package:axichat/src/chat/models/email_timeline_body.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/anti_abuse_sync.dart';
import 'package:axichat/src/common/chat_subject_codec.dart';
import 'package:axichat/src/common/html_content.dart';
import 'package:axichat/src/common/synthetic_forward.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/email/util/delta_jids.dart';
import 'package:axichat/src/email/util/synthetic_forward_html.dart';
import 'package:axichat/src/localization/app_locale_resolution.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/storage/models/message_models.dart';
import 'package:axichat/src/storage/models/settings_sync_models.dart';
import 'package:drift/drift.dart' hide JsonKey;
import 'package:equatable/equatable.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

part 'chat_models.freezed.dart';
part 'chat_models.g.dart';

class ChatUnreadCounts extends Equatable {
  const ChatUnreadCounts({
    required this.chats,
    required this.requests,
    this.byAccount = const {},
    this.requestIds = const [],
  });

  final int chats;
  final int requests;
  final List<String> requestIds;

  @override
  List<Object?> get props => [chats, requests, byAccount, requestIds];
  final Map<
    ({String? accountJid, MessageTransport transport}),
    ({int chats, int requests})
  >
  byAccount;

  ({int chats, int requests}) forScope({
    String? accountJid,
    MessageTransport? transport,
  }) {
    if (accountJid == null && transport == null) {
      return (chats: chats, requests: requests);
    }
    var chatCount = 0;
    var requestCount = 0;
    for (final entry in byAccount.entries) {
      if ((accountJid == null || entry.key.accountJid == accountJid) &&
          (transport == null || entry.key.transport == transport)) {
        chatCount += entry.value.chats;
        requestCount += entry.value.requests;
      }
    }
    return (chats: chatCount, requests: requestCount);
  }
}

enum Subscription {
  none,
  to,
  from,
  both;

  static Subscription fromString(String value) => switch (value) {
    'to' => to,
    'from' => from,
    'both' => both,
    _ => none,
  };

  bool get isNone => this == none;

  bool get isTo => this == to;

  bool get isFrom => this == from;

  bool get isBoth => this == both;

  bool get grantsPresence => isFrom || isBoth;
}

enum Ask {
  subscribe,
  subscribed;

  static Ask? fromString(String? value) => switch (value) {
    'subscribe' => subscribe,
    'subscribed' => subscribed,
    _ => null,
  };

  bool get isSubscribe => this == subscribe;

  bool get isSubscribed => this == subscribed;
}

@HiveType(typeId: 1)
enum Presence {
  @HiveField(0)
  unavailable,
  @HiveField(1)
  xa,
  @HiveField(2)
  away,
  @HiveField(3)
  dnd,
  @HiveField(4)
  chat,
  @HiveField(5)
  unknown;

  bool get isUnavailable => this == unavailable;

  bool get isXa => this == xa;

  bool get isAway => this == away;

  bool get isDnd => this == dnd;

  bool get isChat => this == chat;

  bool get isUnknown => this == unknown;

  static Presence fromString(String? value) => switch (value) {
    'unavailable' => unavailable,
    'xa' => xa,
    'away' => away,
    'dnd' => dnd,
    'chat' => chat,
    _ => unknown,
  };
}

@Freezed(toJson: false, fromJson: false)
abstract class RosterItem with _$RosterItem implements Insertable<RosterItem> {
  const factory RosterItem({
    required String jid,
    @Default(false) bool isRoom,
    required String title,
    required Presence presence,
    required Subscription subscription,
    String? status,
    Ask? ask,
    String? avatarPath,
    String? avatarHash,
    String? contactID,
    String? contactAvatarPath,
    String? contactDisplayName,
    @Default(<String>[]) List<String> groups,
    DateTime? addedAt,
  }) = _RosterItem;

  const factory RosterItem.fromDb({
    required String jid,
    @Default(false) bool isRoom,
    required String title,
    required Presence presence,
    required String? status,
    required String? avatarPath,
    required String? avatarHash,
    required Subscription subscription,
    required Ask? ask,
    required String? contactID,
    required String? contactAvatarPath,
    required String? contactDisplayName,
    @Default(<String>[]) List<String> groups,
    DateTime? addedAt,
  }) = _RosterItemFromDb;

  factory RosterItem.fromJid(String jid) => RosterItem(
    jid: jid.toString(),
    title: addressDisplayLabel(jid) ?? mox.JID.fromString(jid).local,
    presence: .chat,
    subscription: .both,
  );

  factory RosterItem.fromMox(mox.XmppRosterItem item, {bool isGhost = false}) {
    final subscription = Subscription.fromString(item.subscription);
    return RosterItem(
      jid: item.jid,
      title: item.name?.trim() ?? '',
      presence: subscription.isNone || subscription.isFrom
          ? Presence.unavailable
          : Presence.chat,
      status: null,
      avatarPath: null,
      avatarHash: null,
      subscription: subscription,
      ask: Ask.fromString(item.ask),
      contactID: null,
      contactAvatarPath: null,
      contactDisplayName: null,
      groups: item.groups,
    );
  }

  const RosterItem._();

  String get displayTitle => displayTitleFor(jid, title);

  static String displayTitleFor(String jid, String title, {String? alias}) {
    if (title.trim().isNotEmpty) return title.trim();
    if (alias != null && alias.trim().isNotEmpty) return alias.trim();
    return addressDisplayLabel(jid) ?? jid;
  }

  static String addressKeyFor(String jid) {
    final parsed = parseJid(jid);
    if (parsed == null ||
        parsed.domain.isEmpty ||
        (parsed.resource.isNotEmpty &&
            MessageTransport.xmpp.validatedAddress(jid) == null)) {
      throw const FormatException('Invalid roster JID');
    }
    return parsed.toBare().toString().toLowerCase();
  }

  mox.XmppRosterItem toMox() => mox.XmppRosterItem(
    jid: jid,
    subscription: subscription.name,
    ask: ask?.name,
    name: title.isEmpty ? null : title,
  );

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{
      'address_key': Variable<String>(addressKeyFor(jid)),
      'is_room': Variable<bool>(isRoom),
      'jid': Variable<String>(jid),
      'title': Variable<String>(title),
      'presence': Variable<String>(presence.name),
      'subscription': Variable<String>(subscription.name),
      'ask': Variable<String>(ask?.name),
    };
    if (status != null) {
      map['status'] = Variable<String>(status);
    }
    if (avatarPath != null) {
      map['avatar_path'] = Variable<String>(avatarPath);
    }
    if (avatarHash != null) {
      map['avatar_hash'] = Variable<String>(avatarHash);
    }
    if (contactID != null) {
      map['contact_i_d'] = Variable<String>(contactID);
    }
    if (contactAvatarPath != null) {
      map['contact_avatar_path'] = Variable<String>(contactAvatarPath);
    }
    if (contactDisplayName != null) {
      map['contact_display_name'] = Variable<String>(contactDisplayName);
    }
    if (addedAt != null) map['added_at'] = Variable<DateTime>(addedAt);
    return map;
  }
}

@UseRowClass(RosterItem, constructor: 'fromDb')
class Roster extends Table {
  TextColumn get addressKey => text()();

  BoolColumn get isRoom => boolean().withDefault(const Constant(false))();

  TextColumn get jid => text()();

  TextColumn get title => text()();

  TextColumn get presence => textEnum<Presence>()();

  TextColumn get status => text().nullable()();

  TextColumn get avatarPath => text().nullable()();

  TextColumn get avatarHash => text().nullable()();

  TextColumn get subscription => textEnum<Subscription>()();

  TextColumn get ask => textEnum<Ask>().nullable()();

  TextColumn get contactID => text().nullable()();

  TextColumn get contactAvatarPath => text().nullable()();

  TextColumn get contactDisplayName => text().nullable()();

  DateTimeColumn get addedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {addressKey};
}

@Freezed(toJson: false, fromJson: false)
abstract class Invite with _$Invite implements Insertable<Invite> {
  const factory Invite({
    required String accountJid,
    required String jid,
    required String title,
  }) = _Invite;

  const Invite._();

  (String, String) get key => (accountJid, jid);

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) => {
    'account_jid': Variable<String>(accountJid),
    'jid': Variable<String>(jid),
    'title': Variable<String>(title),
  };
}

@UseRowClass(Invite)
class Invites extends Table {
  TextColumn get accountJid => text()();

  TextColumn get jid => text()();

  TextColumn get title => text()();

  @override
  Set<Column<Object>>? get primaryKey => {accountJid, jid};
}

enum ChatType { chat, groupChat, note }

enum AttachmentAutoDownload {
  blocked,
  allowed;

  bool get isBlocked => this == blocked;

  bool get isAllowed => this == allowed;
}

enum NotificationPreviewSetting {
  show,
  hide;

  bool get isShown => this == show;

  bool get isHidden => this == hide;

  String label({required String showLabel, required String hideLabel}) =>
      isShown ? showLabel : hideLabel;

  bool resolvePreview(bool globalSetting) => isShown ? true : false;

  static bool resolveOverride(
    NotificationPreviewSetting? setting,
    bool globalSetting,
  ) {
    if (setting == null) return globalSetting;
    return setting.resolvePreview(globalSetting);
  }
}

enum ChatNotificationBehavior {
  muted,
  alwaysNotify;

  bool get isMuted => this == muted;

  bool get isAlwaysNotify => this == alwaysNotify;
}

enum UnknownSenderPolicy { requests, chats }

enum ChatRequestPlacement { requests, chats }

enum ChatConversationSetting {
  favorited,
  archived,
  hidden;

  String get syncKey => name;

  bool valueFrom(Chat chat) => switch (this) {
    favorited => chat.favorited,
    archived => chat.archived,
    hidden => chat.hidden,
  };
}

enum ChatSettingId {
  readReceipts,
  typingIndicators,
  emailImageAutoload,
  emailReadReceipts,
  emailSendConfirmation,
  emailComposerWatermark,
  shareSignature,
  attachmentAutoDownload,
  notificationPreview,
  notificationBehavior,
  requestPlacement;

  static const Set<ChatSettingId> syncedSettings = {
    readReceipts,
    typingIndicators,
    emailImageAutoload,
    emailReadReceipts,
    emailSendConfirmation,
    emailComposerWatermark,
    shareSignature,
    attachmentAutoDownload,
    requestPlacement,
  };

  static final Set<String> deviceOnlyKeys = Set.unmodifiable(
    values
        .where((setting) => !syncedSettings.contains(setting))
        .map((setting) => setting.syncKey),
  );

  String get syncKey => switch (this) {
    ChatSettingId.readReceipts => 'read_receipts',
    ChatSettingId.typingIndicators => 'typing_indicators',
    ChatSettingId.emailImageAutoload => 'email_image_autoload',
    ChatSettingId.emailReadReceipts => 'email_read_receipts',
    ChatSettingId.emailSendConfirmation => 'email_send_confirmation',
    ChatSettingId.emailComposerWatermark => 'email_composer_watermark',
    ChatSettingId.shareSignature => 'share_signature',
    ChatSettingId.attachmentAutoDownload => 'attachment_auto_download',
    ChatSettingId.notificationPreview => 'notification_preview',
    ChatSettingId.notificationBehavior => 'notification_behavior',
    ChatSettingId.requestPlacement => 'request_placement',
  };

  Object? syncValueFrom(Chat chat) => switch (this) {
    ChatSettingId.readReceipts => chat.markerResponsive,
    ChatSettingId.typingIndicators => chat.typingIndicatorsEnabled,
    ChatSettingId.emailImageAutoload => chat.emailRemoteImagesEnabled,
    ChatSettingId.emailReadReceipts => chat.emailReadReceiptsEnabled,
    ChatSettingId.emailSendConfirmation => chat.emailSendConfirmationEnabled,
    ChatSettingId.emailComposerWatermark => chat.emailComposerWatermarkEnabled,
    ChatSettingId.shareSignature => chat.shareSignatureEnabled,
    ChatSettingId.attachmentAutoDownload => chat.attachmentAutoDownload?.name,
    ChatSettingId.notificationPreview => chat.notificationPreviewSetting?.name,
    ChatSettingId.notificationBehavior =>
      chat.notificationBehaviorSyncValue?.name,
    ChatSettingId.requestPlacement => chat.requestPlacement?.name,
  };

  Chat applyOverrideValue(Chat chat, Object? value) {
    final normalizedValue = value?.toString().trim();
    return switch (this) {
      ChatSettingId.requestPlacement => chat.copyWith(
        requestPlacement: switch (normalizedValue) {
          'requests' => ChatRequestPlacement.requests,
          'chats' => ChatRequestPlacement.chats,
          _ => null,
        },
      ),
      ChatSettingId.readReceipts => chat.copyWith(
        markerResponsive: value is bool ? value : null,
      ),
      ChatSettingId.typingIndicators => chat.copyWith(
        typingIndicatorsEnabled: value is bool ? value : null,
      ),
      ChatSettingId.emailImageAutoload => chat.copyWith(
        emailRemoteImagesEnabled: value is bool ? value : null,
      ),
      ChatSettingId.emailReadReceipts => chat.copyWith(
        emailReadReceiptsEnabled: value is bool ? value : null,
      ),
      ChatSettingId.emailSendConfirmation => chat.copyWith(
        emailSendConfirmationEnabled: value is bool ? value : null,
      ),
      ChatSettingId.emailComposerWatermark => chat.copyWith(
        emailComposerWatermarkEnabled: value is bool ? value : null,
      ),
      ChatSettingId.shareSignature => chat.copyWith(
        shareSignatureEnabled: value is bool ? value : null,
      ),
      ChatSettingId.attachmentAutoDownload => chat.copyWith(
        attachmentAutoDownload: switch (normalizedValue) {
          'allowed' => AttachmentAutoDownload.allowed,
          'blocked' => AttachmentAutoDownload.blocked,
          _ => null,
        },
      ),
      ChatSettingId.notificationPreview => chat.copyWith(
        notificationPreviewSetting: switch (normalizedValue) {
          'show' => NotificationPreviewSetting.show,
          'hide' => NotificationPreviewSetting.hide,
          _ => null,
        },
      ),
      ChatSettingId.notificationBehavior => chat.copyWith(
        notificationBehavior: switch (normalizedValue) {
          'muted' => ChatNotificationBehavior.muted,
          'alwaysNotify' => ChatNotificationBehavior.alwaysNotify,
          _ => null,
        },
        muted: normalizedValue == ChatNotificationBehavior.muted.name,
      ),
    };
  }

  Chat clearOverrideValue(Chat chat) => applyOverrideValue(chat, null);
}

@Freezed(toJson: false, fromJson: false)
abstract class Chat with _$Chat implements Insertable<Chat> {
  const factory Chat({
    required String chatId,
    required String title,
    required ChatType type,
    required DateTime lastChangeTimestamp,
    @Default(MessageTransport.xmpp) MessageTransport transport,
    String? myNickname,
    String? avatarPath,
    String? avatarHash,
    ChatMessagePreview? latestMessage,
    String? alert,
    @Default(0) int unreadCount,
    @Default(false) bool open,
    @Default(false) bool muted,
    @Default(false) bool invitePromptDismissed,
    NotificationPreviewSetting? notificationPreviewSetting,
    ChatNotificationBehavior? notificationBehavior,
    ChatRequestPlacement? requestPlacement,
    @Default(false) bool providerInboxHistory,
    @Default(false) bool knownSender,
    @Default(false) bool ownedSender,
    @Default(false) bool savedContact,
    @Default(true) bool hasNonSpamMessages,
    @Default(false) bool isMessageRequest,
    @Default(false) bool favorited,
    @Default(false) bool archived,
    String? archiveSourceChatId,
    @Default(false) bool hidden,
    @Default(false) bool provisional,
    @Default(false) bool pendingRoomBookmark,
    @Default(false) bool spam,
    DateTime? spamUpdatedAt,
    bool? markerResponsive,
    bool? shareSignatureEnabled,
    AttachmentAutoDownload? attachmentAutoDownload,
    bool? emailRemoteImagesEnabled,
    bool? typingIndicatorsEnabled,
    bool? emailReadReceiptsEnabled,
    bool? emailSendConfirmationEnabled,
    bool? emailComposerWatermarkEnabled,
    @Default(<String, dynamic>{}) Map<String, dynamic> chatSettingsPendingPatch,
    @Default(EncryptionProtocol.none) EncryptionProtocol encryptionProtocol,
    String? contactID,
    ({String jid, String title})? rosterContact,
    String? contactDisplayName,
    String? contactAvatarPath,
    String? contactAvatarHash,
    String? contactJid,
    String? accountJid,
    String? peerJid,
    mox.ChatState? chatState,
    int? deltaChatId,
    String? emailAddress,
    String? emailFromAddress,
  }) = _Chat;

  const factory Chat.fromDb({
    required String chatId,
    required String title,
    required ChatType type,
    required String? myNickname,
    required String? avatarPath,
    required String? avatarHash,
    ChatMessagePreview? latestMessage,
    required String? alert,
    required DateTime lastChangeTimestamp,
    required MessageTransport transport,
    required int unreadCount,
    required bool open,
    required bool muted,
    required bool invitePromptDismissed,
    @Default(null) NotificationPreviewSetting? notificationPreviewSetting,
    @Default(null) ChatNotificationBehavior? notificationBehavior,
    @Default(null) ChatRequestPlacement? requestPlacement,
    @Default(false) bool providerInboxHistory,
    @Default(false) bool knownSender,
    @Default(false) bool ownedSender,
    @Default(false) bool savedContact,
    @Default(true) bool hasNonSpamMessages,
    @Default(false) bool isMessageRequest,
    required bool favorited,
    required bool archived,
    required String? archiveSourceChatId,
    required bool hidden,
    @Default(false) bool provisional,
    @Default(false) bool pendingRoomBookmark,
    required bool spam,
    required DateTime? spamUpdatedAt,
    @Default(null) bool? markerResponsive,
    @Default(null) bool? shareSignatureEnabled,
    @Default(null) AttachmentAutoDownload? attachmentAutoDownload,
    @Default(null) bool? emailRemoteImagesEnabled,
    @Default(null) bool? typingIndicatorsEnabled,
    @Default(null) bool? emailReadReceiptsEnabled,
    @Default(null) bool? emailSendConfirmationEnabled,
    @Default(null) bool? emailComposerWatermarkEnabled,
    @Default(<String, dynamic>{}) Map<String, dynamic> chatSettingsPendingPatch,
    required EncryptionProtocol encryptionProtocol,
    required String? contactID,
    @Default(null) ({String jid, String title})? rosterContact,
    required String? contactDisplayName,
    required String? contactAvatarPath,
    required String? contactAvatarHash,
    required String? contactJid,
    required String? accountJid,
    required String? peerJid,
    required mox.ChatState? chatState,
    required int? deltaChatId,
    required String? emailAddress,
    required String? emailFromAddress,
  }) = _ChatFromDb;

  factory Chat.xmpp({
    required String chatId,
    required String accountJid,
    required String peerJid,
  }) => Chat(
    chatId: chatId,
    title: addressDisplayLabel(peerJid) ?? mox.JID.fromString(peerJid).local,
    type: ChatType.chat,
    lastChangeTimestamp: DateTime.now(),
    transport: MessageTransport.xmpp,
    contactJid: peerJid,
    accountJid: accountJid,
    peerJid: peerJid,
  );

  factory Chat.email({
    required String chatId,
    required String emailAddress,
    String? contactJid,
  }) => Chat(
    chatId: chatId,
    title: addressAutocompleteParts(emailAddress)?.localPart ?? emailAddress,
    type: ChatType.chat,
    lastChangeTimestamp: DateTime.now(),
    transport: MessageTransport.email,
    contactJid: contactJid ?? emailAddress,
    emailAddress: emailAddress,
  );

  const Chat._();

  static final emptyActivityTimestamp = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  );

  EmailBlockRule? emailContentBlockRule(Message message) {
    if (message.chatId != chatId) return null;
    return EmailBlockRule.forMailbox(
      accountJid,
      message.isFromAccount(accountJid) ? peerJid : message.senderJid,
    );
  }

  bool canShowEmailImagesFor(Message message) =>
      message.chatId == chatId &&
      !isDetachedArchive &&
      !message.providerSpam &&
      !spam;

  bool canRememberEmailImagesFor(Message message) =>
      canShowEmailImagesFor(message) &&
      !isMessageRequest &&
      chatSettingsSyncIdentity != null &&
      type == ChatType.chat &&
      sameNormalizedAddressValue(peerJid, message.senderJid) &&
      !sameNormalizedAddressValue(accountJid, message.senderJid) &&
      accountJid?.isNotEmpty == true;

  bool allowsEmailRemoteImages({required bool globalEnabled}) =>
      !spam &&
      !isMessageRequest &&
      (!providerInboxHistory ||
          knownSender ||
          requestPlacement == ChatRequestPlacement.chats ||
          emailRemoteImagesEnabled == true) &&
      (emailRemoteImagesEnabled ?? globalEnabled);

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{
      'jid': Variable<String>(chatId),
      'title': Variable<String>(title),
      'type': Variable<int>(type.index),
      'alert': Variable<String>(alert),
      'last_change_timestamp': Variable<DateTime>(lastChangeTimestamp),
      'transport': Variable<int>(transport.index),
      'unread_count': Variable<int>(unreadCount),
      'open': Variable<bool>(open),
      'muted': Variable<bool>(muted),
      'invite_prompt_dismissed': Variable<bool>(invitePromptDismissed),
      'favorited': Variable<bool>(favorited),
      'archived': Variable<bool>(archived),
      'hidden': Variable<bool>(hidden),
      'provisional': Variable<bool>(provisional),
      'pending_room_bookmark': Variable<bool>(pendingRoomBookmark),
      'spam': Variable<bool>(spam),
      'encryption_protocol': Variable<int>(encryptionProtocol.index),
    };
    if (providerInboxHistory) {
      map['provider_inbox_history'] = const Variable<bool>(true);
    }
    if (archiveSourceChatId != null) {
      map['archive_source_jid'] = Variable<String>(archiveSourceChatId!);
    }
    if (myNickname != null) {
      map['my_nickname'] = Variable<String>(myNickname);
    }
    if (avatarPath != null) {
      map['avatar_path'] = Variable<String>(avatarPath);
    }
    if (avatarHash != null) {
      map['avatar_hash'] = Variable<String>(avatarHash);
    }
    if (contactID != null) {
      map['contact_i_d'] = Variable<String>(contactID);
    }
    if (contactDisplayName != null) {
      map['contact_display_name'] = Variable<String>(contactDisplayName);
    }
    if (contactAvatarPath != null) {
      map['contact_avatar_path'] = Variable<String>(contactAvatarPath);
    }
    if (contactAvatarHash != null) {
      map['contact_avatar_hash'] = Variable<String>(contactAvatarHash);
    }
    if (contactJid != null) {
      map['contact_jid'] = Variable<String>(contactJid);
    }
    if (accountJid != null) {
      map['account_jid'] = Variable<String>(accountJid);
    }
    if (peerJid != null) {
      map['peer_jid'] = Variable<String>(peerJid);
    }
    if (chatState != null) {
      map['chat_state'] = Variable<String>(chatState!.name);
    }
    if (deltaChatId != null) {
      map['delta_chat_id'] = Variable<int>(deltaChatId);
    }
    if (emailAddress != null) {
      map['email_address'] = Variable<String>(emailAddress);
    }
    if (emailFromAddress != null) {
      map['email_from_address'] = Variable<String>(emailFromAddress);
    }
    if (spamUpdatedAt != null) {
      map['spam_updated_at'] = Variable<DateTime>(spamUpdatedAt!);
    }
    return map;
  }
}

@UseRowClass(Chat, constructor: 'fromDb')
@TableIndex(name: 'idx_chats_last_change', columns: {#lastChangeTimestamp})
@TableIndex(
  name: 'idx_chats_xmpp_identity',
  columns: {#accountJid, #peerJid},
  unique: true,
)
class Chats extends Table {
  TextColumn get chatId => text().named('jid')();

  TextColumn get title => text()();

  IntColumn get type => intEnum<ChatType>()();

  IntColumn get transport =>
      intEnum<MessageTransport>().withDefault(const Constant(0))();

  TextColumn get myNickname => text().nullable()();

  TextColumn get avatarPath => text().nullable()();

  TextColumn get avatarHash => text().nullable()();

  TextColumn get alert => text().nullable()();

  DateTimeColumn get lastChangeTimestamp => dateTime()();

  IntColumn get unreadCount => integer().withDefault(const Constant(0))();

  BoolColumn get open => boolean().withDefault(const Constant(false))();

  BoolColumn get providerInboxHistory =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get muted => boolean().withDefault(const Constant(false))();

  BoolColumn get invitePromptDismissed =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get favorited => boolean().withDefault(const Constant(false))();

  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  TextColumn get archiveSourceChatId =>
      text().named('archive_source_jid').nullable()();

  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  BoolColumn get provisional => boolean().withDefault(const Constant(false))();

  BoolColumn get pendingRoomBookmark =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get spam => boolean().withDefault(const Constant(false))();

  DateTimeColumn get spamUpdatedAt => dateTime().nullable()();

  IntColumn get encryptionProtocol =>
      intEnum<EncryptionProtocol>().withDefault(const Constant(1))();

  TextColumn get contactID => text().nullable()();

  TextColumn get contactDisplayName => text().nullable()();

  TextColumn get contactAvatarPath => text().nullable()();

  TextColumn get contactAvatarHash => text().nullable()();

  TextColumn get contactJid => text().nullable()();

  TextColumn get accountJid => text().nullable()();

  TextColumn get peerJid => text().nullable()();

  TextColumn get chatState => textEnum<mox.ChatState>().nullable()();

  IntColumn get deltaChatId => integer().nullable()();

  TextColumn get emailAddress => text().nullable()();

  TextColumn get emailFromAddress => text().nullable()();

  @override
  Set<Column> get primaryKey => {chatId};

  @override
  List<String> get customConstraints => const <String>[
    'CHECK ((account_jid IS NULL AND peer_jid IS NULL) OR '
        '(account_jid IS NOT NULL AND peer_jid IS NOT NULL))',
    'CHECK (transport != 0 OR type = 2 OR '
        '(account_jid IS NOT NULL AND peer_jid IS NOT NULL))',
  ];
}

extension ChatSettingsSyncModel on Chat {
  ChatNotificationBehavior? get effectiveNotificationBehavior =>
      notificationBehavior ?? (muted ? ChatNotificationBehavior.muted : null);

  ChatNotificationBehavior? get notificationBehaviorSyncValue =>
      effectiveNotificationBehavior;

  Map<String, dynamic> get completeChatSettingsSyncJson =>
      Map<String, dynamic>.unmodifiable(<String, dynamic>{
        for (final settingId in ChatSettingId.syncedSettings)
          settingId.syncKey: settingId.syncValueFrom(this),
      });

  ChatSettingsSyncIdentity? get chatSettingsSyncIdentity {
    final normalizedAccountJid = defaultTransport.addressKey(accountJid);
    final normalizedPeerJid = defaultTransport.addressKey(peerJid);
    if (normalizedAccountJid != null && normalizedPeerJid != null) {
      return ChatSettingsSyncIdentity(
        accountJid: normalizedAccountJid,
        addressKey: normalizedPeerJid,
      );
    }
    if (normalizedAccountJid != null || normalizedPeerJid != null) {
      return null;
    }
    if (!defaultTransport.isEmail) {
      return null;
    }
    final normalizedEmailAddress = MessageTransport.email.addressKey(
      emailAddress,
    );
    if (normalizedEmailAddress == null) {
      return null;
    }
    return ChatSettingsSyncIdentity(
      accountJid: null,
      addressKey: normalizedEmailAddress,
    );
  }

  bool isChatSettingNotSynced(ChatSettingId settingId) {
    return chatSettingsPendingPatch.containsKey(settingId.syncKey);
  }

  Set<ChatSettingId> get unsyncedChatSettingIds {
    return ChatSettingId.syncedSettings.where(isChatSettingNotSynced).toSet();
  }
}

@DataClassName('RecipientAddress')
@TableIndex(name: 'idx_recipient_addresses_last_seen', columns: {#lastSeen})
class RecipientAddresses extends Table {
  TextColumn get address => text()();

  DateTimeColumn get lastSeen => dateTime()();

  @override
  Set<Column> get primaryKey => {address};
}

@DataClassName('EmailChatAccountData')
class EmailChatAccounts extends Table {
  TextColumn get chatId =>
      text().named('chat_jid').references(Chats, #chatId)();

  IntColumn get deltaAccountId => integer().withDefault(const Constant(0))();

  IntColumn get deltaChatId => integer()();

  @override
  Set<Column> get primaryKey => {chatId, deltaAccountId, deltaChatId};

  @override
  List<String> get customConstraints => const [
    'UNIQUE(delta_account_id, delta_chat_id)',
  ];
}

@DataClassName('EmailTrustedContactKeyData')
class EmailTrustedContactKeys extends Table {
  IntColumn get deltaAccountId => integer().withDefault(const Constant(0))();

  TextColumn get address => text()();

  TextColumn get fingerprint => text()();

  IntColumn get deltaContactId => integer()();

  IntColumn get deltaChatId => integer()();

  TextColumn get identityBinding => text()();

  TextColumn get userIdsJson => text().nullable()();

  DateTimeColumn get importedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {deltaAccountId, address};
}

class Contact extends Equatable implements Insertable<Contact> {
  const Contact._({
    required this.chat,
    required this.address,
    required this.providedDisplayName,
    required this.transport,
    this.nativeID,
  });

  factory Contact.fromDb({
    required String nativeID,
    required String jid,
    String? displayName,
  }) => Contact._(
    nativeID: nativeID,
    chat: null,
    address: jid,
    providedDisplayName: displayName,
    transport: null,
  );

  factory Contact.chat({required Chat chat, MessageTransport? transport}) =>
      Contact._(
        chat: chat,
        address: chat.emailAddress,
        providedDisplayName: chat.contactDisplayName,
        transport: transport ?? chat.defaultTransport,
      );

  Contact.address({
    required String address,
    this.nativeID,
    String? displayName,
    this.transport,
  }) : address = address.trim(),
       chat = null,
       providedDisplayName = displayName == null || displayName.trim().isEmpty
           ? null
           : displayName.trim();

  final String? nativeID;
  final Chat? chat;
  final String? address;
  final String? providedDisplayName;
  final MessageTransport? transport;

  bool get hasBackingChat => chat != null;

  String? get chatId {
    final value = chat?.chatId.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  String get key => chat?.chatId ?? normalizedAddress ?? address!;

  MessageTransport? get configuredTransport =>
      transport ?? chat?.defaultTransport;

  MessageTransport? get hintedTransport => hintTransportForAddress(address);

  bool get isEmailBacked => chat?.isEmailBacked ?? false;

  bool get supportsEmail {
    final targetChat = chat;
    if (targetChat != null) {
      return targetChat.supportsEmail;
    }
    return resolvedAddress?.isNotEmpty == true;
  }

  bool get hasWelcomeAddress =>
      chat?.hasWelcomeAddress ?? isAxichatWelcomeThreadJid(resolvedAddress);

  bool get hasEmailThread => chat?.defaultTransport.isEmail ?? false;

  bool get hasXmppThread => chat != null && !(chat!.defaultTransport.isEmail);

  EncryptionProtocol get encryptionProtocol {
    final targetChat = chat;
    if (targetChat != null) {
      return targetChat.encryptionProtocol;
    }
    return configuredTransport?.isXmpp == true
        ? EncryptionProtocol.defaultDirectXmpp
        : EncryptionProtocol.none;
  }

  ChatType get chatType => chat?.type ?? ChatType.chat;

  String? get resolvedAddress {
    final trimmed = address?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  String? get normalizedOrResolvedAddress =>
      normalizedAddress ?? resolvedAddress;

  String? get remoteAddress {
    final threadedAddress = chat?.peerJid?.trim();
    if (threadedAddress != null && threadedAddress.isNotEmpty) {
      return threadedAddress;
    }
    return resolvedAddress;
  }

  String? get bareRemoteAddress {
    final value = chat == null ? resolvedAddress : chat!.peerJid;
    return switch (configuredTransport) {
      final transport? => transport.validatedAddress(value),
      null => normalizeAddress(value),
    };
  }

  String? get effectiveAvatarPath {
    final currentChat = chat;
    if (currentChat == null) {
      return null;
    }
    final primary = currentChat.avatarPath?.trim();
    if (primary != null && primary.isNotEmpty) {
      return primary;
    }
    final contact = currentChat.contactAvatarPath?.trim();
    if (contact != null && contact.isNotEmpty) {
      return contact;
    }
    return null;
  }

  String get jid {
    final value = resolvedAddress;
    if (value != null && value.isNotEmpty) {
      return value;
    }
    final protocolJid = chat?.peerJid;
    if (protocolJid != null && protocolJid.isNotEmpty) {
      return protocolJid;
    }
    throw StateError('Contact has no jid.');
  }

  String? get recipientId {
    final existingChatId = chatId;
    if (existingChatId != null && existingChatId.isNotEmpty) {
      return existingChatId;
    }
    return resolvedAddress;
  }

  String? get preferredEmailAddress {
    final chatEmail = chat?.emailAddress?.trim();
    if (chatEmail != null && chatEmail.isNotEmpty) {
      return chatEmail;
    }
    final protocolJid = chat?.peerJid;
    if (protocolJid != null && protocolJid.isNotEmpty) {
      return protocolJid;
    }
    return resolvedAddress;
  }

  List<String> get identityAddresses => _identityAddresses([
    address,
    chat?.contactJid,
    chat?.emailAddress,
    chat?.peerJid,
  ]);

  List<String> get normalizedIdentityKeys =>
      _normalizedIdentityKeys(identityAddresses);

  String get displayName => localizedDisplayName();

  String localizedDisplayName([AppLocalizations? l10n]) {
    final chatDisplayName = chat?.localizedDisplayName(l10n).trim();
    if (chatDisplayName != null && chatDisplayName.isNotEmpty) {
      return chatDisplayName;
    }
    final resolvedDisplayName = providedDisplayName?.trim();
    if (resolvedDisplayName != null && resolvedDisplayName.isNotEmpty) {
      return resolvedDisplayName;
    }
    final resolved = resolvedAddress;
    if (resolved != null && resolved.isNotEmpty) {
      return resolved;
    }
    return jid;
  }

  String get colorSeed => chat?.chatId ?? resolvedAddress ?? key;

  bool matchesChatId(String chatId) {
    final trimmed = chatId.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final existingChatId = this.chatId;
    return existingChatId != null &&
        existingChatId.isNotEmpty &&
        existingChatId == trimmed;
  }

  bool get needsTransportSelection {
    return chat == null && transport == null && resolvedAddress != null;
  }

  Contact withTransport(MessageTransport nextTransport) {
    if (transport == nextTransport || chat != null) {
      return this;
    }
    final candidate = resolvedAddress;
    if (candidate == null || candidate.isEmpty) {
      return this;
    }
    return Contact.address(
      nativeID: nativeID,
      address: candidate,
      displayName: providedDisplayName,
      transport: nextTransport,
    );
  }

  String? get normalizedAddress {
    final value = address?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value.toLowerCase();
  }

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) {
    final storedNativeID = nativeID?.trim();
    final storedJid = resolvedAddress;
    final storedDisplayName = providedDisplayName?.trim();
    if (storedNativeID == null ||
        storedNativeID.isEmpty ||
        storedJid == null ||
        storedJid.isEmpty) {
      throw StateError(
        'Cannot persist transient Contact without nativeID and jid.',
      );
    }
    return <String, Expression<Object>>{
      'native_i_d': Variable<String>(storedNativeID),
      'jid': Variable<String>(storedJid),
      if (storedDisplayName != null && storedDisplayName.isNotEmpty)
        'display_name': Variable<String>(storedDisplayName),
    };
  }

  @override
  List<Object?> get props => [
    nativeID,
    chat?.chatId,
    address,
    providedDisplayName,
    transport,
  ];
}

@UseRowClass(Contact, constructor: 'fromDb')
class Contacts extends Table {
  TextColumn get nativeID => text()();

  TextColumn get jid => text()();

  TextColumn get displayName => text().nullable()();

  @override
  Set<Column> get primaryKey => {nativeID};
}

@DataClassName('ContactPreference')
class ContactPreferences extends Table {
  TextColumn get addressKey => text()();

  BoolColumn get favorited => boolean().withDefault(const Constant(false))();

  TextColumn get displayNameOverride => text().nullable()();

  TextColumn get folderCollectionId => text().nullable()();

  DateTimeColumn get folderRuleUpdatedAt => dateTime().nullable()();

  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.timestamp().toUtc())();

  @override
  Set<Column> get primaryKey => {addressKey};
}

extension ChatThreadExtension on Chat {
  bool get isDetachedArchive =>
      archiveSourceChatId?.trim().isNotEmpty == true ||
      isInternalArchiveStorageJid(chatId);

  bool get isSelfChat =>
      type == ChatType.chat &&
      !isDetachedArchive &&
      sameNormalizedAddressValue(accountJid, peerJid);

  bool ownsXmppAccount(String principalAccountJid) =>
      accountJid != null &&
      sameNormalizedAddressValue(
        accountJid,
        validatedBareAddress(principalAccountJid),
      );

  bool isLinkedChat(String principalAccountJid) =>
      accountJid != null &&
      !sameNormalizedAddressValue(
        accountJid,
        validatedBareAddress(principalAccountJid),
      );

  bool isLinkedXmppChat(String principalAccountJid) =>
      defaultTransport.isXmpp && isLinkedChat(principalAccountJid);

  bool canReceiveReplyFrom({
    required Chat sourceChat,
    required String principalAccountJid,
  }) {
    if (type != ChatType.chat || sourceChat.type != ChatType.chat) {
      return false;
    }
    final targetAccountJid = defaultTransport.addressKey(accountJid);
    final targetPeerJid = defaultTransport.addressKey(peerJid);
    final sourceAccountJid = sourceChat.defaultTransport.addressKey(
      sourceChat.accountJid,
    );
    final sourcePeerJid = sourceChat.defaultTransport.addressKey(
      sourceChat.peerJid,
    );
    final principalJid = normalizedBareAddressValue(principalAccountJid);
    if (targetAccountJid == null ||
        targetPeerJid == null ||
        sourceAccountJid == null ||
        sourcePeerJid == null ||
        principalJid == null ||
        !sameNormalizedAddressValue(targetPeerJid, sourcePeerJid)) {
      return false;
    }
    if (sameNormalizedAddressValue(targetAccountJid, sourceAccountJid)) {
      return true;
    }
    return sameNormalizedAddressValue(targetAccountJid, principalJid) &&
        !sameNormalizedAddressValue(sourceAccountJid, principalJid);
  }
}

bool isInternalArchiveStorageJid(String? value) {
  final normalized = value?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) {
    return false;
  }
  final separatorIndex = normalized.lastIndexOf('--arch--');
  if (separatorIndex <= 0) {
    return false;
  }
  final suffix = normalized.substring(separatorIndex + '--arch--'.length);
  if (suffix.isEmpty) {
    return false;
  }
  for (final codeUnit in suffix.codeUnits) {
    final isDigit = codeUnit >= 48 && codeUnit <= 57;
    final isHexLetter = codeUnit >= 97 && codeUnit <= 102;
    if (!isDigit && !isHexLetter) {
      return false;
    }
  }
  return true;
}

bool isAxichatWelcomeThreadJid(String? jid) {
  return jid?.trim().toLowerCase() == ChatSystemThreadExtension.welcomeJid;
}

extension ChatSystemThreadExtension on Chat {
  static const welcomeJid = 'axichat@welcome.axichat.invalid';

  bool get hasWelcomeAddress => isAxichatWelcomeThreadJid(peerJid);

  bool _isPrincipalWelcomeXmppChat(String? principalJid) =>
      chatId == welcomeJid &&
      peerJid == welcomeJid &&
      type == ChatType.chat &&
      !isDetachedArchive &&
      transport.isXmpp &&
      accountJid != null &&
      accountJid == validatedBareAddress(principalJid);

  bool isSignupWelcomeChat(String? principalJid) =>
      _isPrincipalWelcomeXmppChat(principalJid) && !isEmailBacked;

  bool canReactToMessage(Message message, {required String? principalJid}) =>
      message.chatId == chatId &&
      (!hasWelcomeAddress || _isPrincipalWelcomeXmppChat(principalJid)) &&
      message.canSendXmppReaction(chatDefaultTransport: defaultTransport);

  bool get isAxiImServerAnnouncementThread =>
      isAxiImServerAnnouncementJid(peerJid);
}

int compareChatsByMessageActivity(Chat a, Chat b, {bool newestFirst = true}) {
  final left = a._messageOrRoomActivity;
  final right = b._messageOrRoomActivity;
  if (left == null && right == null) {
    return compareChatsByLastChangeTimestamp(a, b, newestFirst: newestFirst);
  }
  if (left == null) return 1;
  if (right == null) return -1;
  final order = newestFirst ? right.compareTo(left) : left.compareTo(right);
  if (order != 0) return order;
  return a.chatId.compareTo(b.chatId);
}

int compareChatsByLastChangeTimestamp(
  Chat a,
  Chat b, {
  bool newestFirst = true,
}) {
  final timestampOrder = newestFirst
      ? b.lastChangeTimestamp.compareTo(a.lastChangeTimestamp)
      : a.lastChangeTimestamp.compareTo(b.lastChangeTimestamp);
  if (timestampOrder != 0) {
    return timestampOrder;
  }
  return a.chatId.compareTo(b.chatId);
}

extension ChatTransportExtension on Chat {
  bool get isXmppRoom => type == ChatType.groupChat && defaultTransport.isXmpp;

  DateTime? get _messageOrRoomActivity =>
      latestMessage?.timestamp ??
      (isXmppRoom && lastChangeTimestamp.isAfter(Chat.emptyActivityTimestamp)
          ? lastChangeTimestamp
          : null);

  bool get canChooseConversationAccount =>
      type == ChatType.chat &&
      !isDetachedArchive &&
      !hasWelcomeAddress &&
      !isAxiImServerAnnouncementThread &&
      defaultTransport.validatedAddress(accountJid) != null &&
      defaultTransport.validatedAddress(peerJid) != null;

  bool get supportsEmail => defaultTransport.isEmail || isEmailBacked;

  bool get supportsXmpp =>
      defaultTransport.isXmpp || (type == ChatType.chat && isAxiContact);

  bool get isAxiContact {
    return peerJid?.isAxiJid ?? false;
  }

  bool get supportsAxiEmailOutboundOverride =>
      supportsEmailOutboundOverrideForDomain(null);

  bool supportsEmailOutboundOverrideForDomain(String? domain) {
    if (type != ChatType.chat ||
        defaultTransport.isEmail ||
        hasWelcomeAddress) {
      return false;
    }
    final peer = peerJid;
    if (peer == null) {
      return false;
    }
    if (isEmailBacked || peer.isAxiJid) {
      return true;
    }
    return isAxiJid(peer, axiDomain: domain);
  }

  bool get isEmailOnlyContact {
    if (type != ChatType.chat) {
      return false;
    }
    return defaultTransport.isEmail;
  }

  bool get isEmailBacked {
    if (deltaChatId != null) {
      return true;
    }
    final address = emailAddress?.trim();
    if (address != null && address.isNotEmpty) {
      return true;
    }
    final fromAddress = emailFromAddress?.trim();
    if (fromAddress != null && fromAddress.isNotEmpty) {
      return true;
    }
    return false;
  }

  String get antiAbuseTargetAddress {
    final normalizedPeerJid = normalizedAddressValue(peerJid);
    if (normalizedPeerJid == null || normalizedPeerJid.isDeltaPlaceholderJid) {
      throw StateError('Chat has no protocol peer identity.');
    }
    return normalizedPeerJid;
  }

  String get spamSyncTargetJid => antiAbuseTargetAddress;

  MessageTransport get defaultTransport {
    return transport;
  }
}

class EmailHtmlPreviewCache {
  final _entries = <String, EmailHtmlPreview>{};
  int _retainedCharacters = 0;

  EmailHtmlPreview read({
    required String body,
    required String? html,
    required String? subject,
    required EmailTextSource? source,
    required List<dynamic>? sections,
    required bool hydrated,
    required bool markedForward,
  }) {
    EmailHtmlPreview derive() => EmailHtmlPreview.fromSource(
      body: body,
      html: html,
      subject: subject,
      source: source,
      sections: sections,
      hydrated: hydrated,
      markedForward: markedForward,
    );
    if (html == null &&
        sections == null &&
        !EmailTextSource.hasLegacyHtml(body, source)) {
      return derive();
    }
    final key = HtmlContentCodec.emailDerivationCacheKey(
      jsonEncode([
        body,
        html,
        subject,
        source?.name,
        sections,
        hydrated,
        markedForward,
      ]),
    );
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    final preview = derive();
    _entries[key] = preview;
    _retainedCharacters += preview.retainedCharacters;
    while (_entries.length > 256 || _retainedCharacters > 1024 * 1024) {
      _retainedCharacters -= _entries
          .remove(_entries.keys.first)!
          .retainedCharacters;
    }
    return preview;
  }
}

enum _ChatPreviewKind {
  text,
  retracted,
  invite,
  revokedInvite,
  acceptedInvite,
  forward,
  error,
  attachment,
  task,
  media,
  empty,
}

class ChatMessagePreview extends Equatable {
  const ChatMessagePreview._(
    this.timestamp,
    this._kind,
    this.subject,
    this.body,
    this._error,
    this._failedTransport,
    this._filename,
    this._taskTitle, {
    this.searchSource,
    this.pendingSource,
  });

  final ({({String chatId, String stanzaId}) id, bool hasAttachment})?
  pendingSource;

  bool get needsTemporaryPreview =>
      pendingSource != null && subject.isEmpty && body.isEmpty;

  const ChatMessagePreview.activityOnly(DateTime timestamp)
    : this._(
        timestamp,
        _ChatPreviewKind.media,
        '',
        '',
        MessageError.none,
        null,
        null,
        null,
      );

  factory ChatMessagePreview.pendingEmail({
    required ({String chatId, String stanzaId}) id,
    required bool hasAttachment,
    required DateTime timestamp,
    required String? subject,
    required String? body,
    required EmailTextSource? source,
    String? filename,
    String? taskTitle,
    MessageError error = MessageError.none,
    MessageTransport? failedTransport,
  }) {
    final title = _collapse(subject);
    final text = body ?? '';
    final plain = EmailTextSource.hasLegacyHtml(text, source) ? '' : text;
    return ChatMessagePreview._(
      timestamp,
      title.isEmpty && plain.isEmpty
          ? _ChatPreviewKind.media
          : _ChatPreviewKind.text,
      title,
      title.isEmpty ? _collapse(plain) : '',
      error,
      failedTransport,
      filename?.trim(),
      taskTitle?.trim(),
      searchSource: title.isNotEmpty && plain.isNotEmpty
          ? (subject: subject, body: plain, original: null)
          : null,
      pendingSource: (id: id, hasAttachment: hasAttachment),
    );
  }

  ChatMessagePreview resolvedEmail(ChatMessagePreview? prepared) {
    final text = prepared ?? this;
    return ChatMessagePreview._(
      timestamp,
      text._kind,
      text.subject,
      text.body,
      _error,
      _failedTransport,
      _filename,
      _taskTitle,
      searchSource: text.searchSource,
    );
  }

  factory ChatMessagePreview.storedEmail({
    required DateTime timestamp,
    required String kind,
    required String subject,
    required String body,
    required MessageError error,
    required String? filename,
    required String? taskTitle,
    required String? searchSubject,
    required String? searchBody,
    required String? searchOriginal,
    MessageTransport? failedTransport,
  }) => ChatMessagePreview._(
    timestamp,
    _ChatPreviewKind.values.byName(kind),
    subject,
    body,
    error,
    failedTransport,
    filename?.trim(),
    taskTitle?.trim(),
    searchSource: searchBody == null
        ? null
        : (subject: searchSubject, body: searchBody, original: searchOriginal),
  );

  String get storedKind => _kind.name;

  factory ChatMessagePreview.fromRow({
    required DateTime timestamp,
    required bool retracted,
    required bool email,
    required String? subject,
    required String? body,
    required String? html,
    required EmailTextSource? textSource,
    required EmailHtmlPreviewCache htmlPreviews,
    required PseudoMessageType? type,
    required MessageError error,
    required String? taskTitle,
    required ({String? filename})? attachment,
    bool edited = false,
    bool markedForward = false,
    bool hydrated = false,
    List<dynamic>? sections,
    MessageTransport? failedTransport,
  }) {
    if (retracted) {
      return ChatMessagePreview._(
        timestamp,
        _ChatPreviewKind.retracted,
        '',
        '',
        MessageError.none,
        null,
        null,
        null,
      );
    }
    final raw = body ?? '';
    final display = email
        ? ChatSubjectCodec.splitEmailBody(body: raw, subject: subject)
        : ChatSubjectCodec.splitDisplayBody(
            body: raw.isEmpty && html != null
                ? HtmlContentCodec.toPlainText(html)
                : raw,
            subject: subject,
          );
    final preview = email && EmailTimelineBody.canTranslate(body, html)
        ? htmlPreviews.read(
            body: raw,
            html: html,
            subject: display.subject,
            source: textSource,
            sections: sections,
            hydrated: hydrated,
            markedForward: markedForward,
          )
        : null;
    final content = forwardedMessageDisplay(
      subject: display.subject,
      body: display.body,
      email: email,
      htmlMarker:
          preview?.hasHtmlMarker ??
          (email && hasSyntheticForwardHtmlMarker(html: html)),
      htmlText: preview?.visibleHtmlText,
    );
    final title = _collapse(content.subject);
    final legacyBody =
        email && EmailTextSource.hasLegacyHtml(content.body, textSource);
    var fallback = legacyBody && preview != null && content.body == raw
        ? preview.original
        : email
        ? EmailTextSource.displayBody(content.body, textSource)
        : content.body;
    if (email && preview == null && fallback.isEmpty && attachment == null) {
      fallback = EmailTimelineBody.largeHtmlFallback(raw, html);
    }
    final usePreview =
        preview != null &&
        !edited &&
        error.isNone &&
        EmailTimelineBody.acceptsDisplay(
          isForwarded: looksForwardedMessageText(
            body: display.body,
            subject: display.subject,
            markedForward: markedForward,
            senderLabel: content.senderLabel,
            htmlText: preview.visibleHtmlText,
          ),
          body: fallback,
          hasHtml: preview.hasResolvedHtml,
          hasAttachment: attachment != null,
          original: preview.original,
          hasForwardEnvelope: preview.hasForwardEnvelope,
        );
    final visibleBody = usePreview ? preview.text : fallback;
    final hasMedia =
        preview?.hasMedia == true ||
        (preview == null && html != null && html.trim().isNotEmpty);
    final summary = content.subject?.trim() == visibleBody.trim()
        ? ''
        : _collapse(visibleBody);
    final task = taskTitle?.trim();
    final kind = switch (type) {
      PseudoMessageType.mucInvite => _ChatPreviewKind.invite,
      PseudoMessageType.mucInviteRevocation => _ChatPreviewKind.revokedInvite,
      PseudoMessageType.mucInviteAccepted => _ChatPreviewKind.acceptedInvite,
      _ when !email && ChatSubjectCodec.containsInviteEnvelope(display.body) =>
        _ChatPreviewKind.invite,
      _
          when !email &&
              ChatSubjectCodec.containsInviteRevocationEnvelope(display.body) =>
        _ChatPreviewKind.revokedInvite,
      _ when summary.isNotEmpty || title.isNotEmpty => _ChatPreviewKind.text,
      _ when content.senderLabel != null => _ChatPreviewKind.forward,
      _ when error.isNotNone => _ChatPreviewKind.error,
      _ when task != null && task.isNotEmpty => _ChatPreviewKind.task,
      _ when attachment != null => _ChatPreviewKind.attachment,
      _ when hasMedia => _ChatPreviewKind.media,
      _ => _ChatPreviewKind.empty,
    };
    final original = _collapse(preview?.original);
    final searchBody = _collapse(
      email && EmailTextSource.hasLegacyHtml(display.body, textSource)
          ? preview?.original ?? fallback
          : display.body,
    );
    return ChatMessagePreview._(
      timestamp,
      kind,
      title,
      summary,
      error,
      failedTransport,
      attachment?.filename?.trim(),
      task,
      searchSource:
          searchBody != summary ||
              content.subject != display.subject ||
              original.isNotEmpty && original != summary
          ? (
              subject: display.subject,
              body: searchBody,
              original: original != searchBody && original != summary
                  ? original
                  : null,
            )
          : null,
    );
  }

  final DateTime timestamp;
  final _ChatPreviewKind _kind;
  final String subject;
  final String body;
  final MessageError _error;
  final MessageTransport? _failedTransport;
  final String? _filename;
  final String? _taskTitle;
  final ({String? subject, String body, String? original})? searchSource;

  ({String subject, String body})? subtitle(AppLocalizations l10n) {
    if (_failedTransport case final transport?) {
      final text = ChatSubjectCodec.readableText(subject: subject, body: body);
      return (
        subject: '',
        body: transport.deliveryFailureText(l10n, _collapse(text)),
      );
    }
    final text = switch (_kind) {
      _ChatPreviewKind.text => body,
      _ChatPreviewKind.task => _taskTitle,
      _ChatPreviewKind.retracted => l10n.chatMessageRetracted,
      _ChatPreviewKind.invite => l10n.chatInviteBodyLabel,
      _ChatPreviewKind.revokedInvite => l10n.chatInviteRevokedLabel,
      _ChatPreviewKind.acceptedInvite => l10n.chatInviteAcceptedLabel,
      _ChatPreviewKind.forward => l10n.chatForwardedMessageHeader,
      _ChatPreviewKind.error => _error.label(l10n),
      _ChatPreviewKind.attachment =>
        _filename?.isNotEmpty == true
            ? l10n.accessibilityAttachmentWithName(_filename!)
            : l10n.accessibilityAttachmentGeneric,
      _ChatPreviewKind.media => null,
      _ChatPreviewKind.empty => l10n.accessibilityMessageNoContent,
    };
    return text == null
        ? null
        : (subject: _kind == _ChatPreviewKind.text ? subject : '', body: text);
  }

  bool contains(String normalizedQuery, AppLocalizations l10n) {
    final visible = subtitle(l10n);
    final phrase = _collapse(normalizedQuery);
    return [
      visible?.subject,
      visible?.body,
      if (subject != visible?.subject) subject,
      if (body != visible?.body) body,
      searchSource?.subject,
      searchSource?.body,
      searchSource?.original,
      _filename,
      _taskTitle,
    ].any((value) {
      final lower = value?.toLowerCase();
      return lower != null &&
          (lower.contains(normalizedQuery) ||
              phrase.isNotEmpty &&
                  phrase != normalizedQuery &&
                  lower.contains(phrase));
    });
  }

  static String _collapse(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  List<Object?> get props => [
    timestamp,
    _kind,
    subject,
    body,
    _error,
    _failedTransport,
    _filename,
    _taskTitle,
    searchSource,
    pendingSource,
  ];
}

extension ChatLabelExtension on Chat {
  ({String subject, String body})? subtitlePreview(AppLocalizations l10n) =>
      latestMessage?.subtitle(l10n);

  String? get recipientSuggestionName =>
      isSelfChat ? contactDisplayName : displayName;

  static final defaultSelfTitle = lookupAppLocalizations(
    appDefaultLocale,
  ).chatSelfTitle;

  String get displayName => localizedDisplayName();

  String localizedDisplayName([AppLocalizations? l10n]) =>
      displayNameWithSelfTitle(l10n?.chatSelfTitle ?? defaultSelfTitle);

  String displayNameWithSelfTitle(String selfTitle) {
    if (rosterContact case final item?) {
      return RosterItem.displayTitleFor(
        item.jid,
        item.title,
        alias: contactDisplayName,
      );
    }
    final display = contactDisplayName?.trim();
    if (display?.isNotEmpty == true) {
      return display!;
    }
    if (isSelfChat) return selfTitle;
    final titleText = title.trim();
    if (titleText.isNotEmpty) {
      return titleText;
    }
    final address = emailAddress?.trim();
    if (address?.isNotEmpty == true) {
      return address!;
    }
    final contact = contactJid?.trim();
    if (contact?.isNotEmpty == true) {
      return contact!;
    }
    final peer = peerJid?.trim();
    return peer == null || peer.isEmpty ? '' : peer;
  }
}

extension ChatIdentityExtension on Chat {
  List<String> get identityAddresses =>
      _identityAddresses([peerJid, emailAddress, contactJid]);

  List<String> get normalizedIdentityKeys =>
      _normalizedIdentityKeys(identityAddresses);
}

List<String> _identityAddresses(List<String?> candidates) {
  final values = <String>[];
  for (final candidate in candidates) {
    final trimmed = candidate?.trim();
    if (trimmed != null && trimmed.isNotEmpty && !values.contains(trimmed)) {
      values.add(trimmed);
    }
  }
  return values;
}

List<String> _normalizedIdentityKeys(List<String> addresses) {
  final values = <String>[];
  for (final address in addresses) {
    final normalized = normalizedAddressValue(address);
    if (normalized != null &&
        normalized.isNotEmpty &&
        !values.contains(normalized)) {
      values.add(normalized);
    }
  }
  return values;
}

@Freezed(toJson: false, fromJson: false)
sealed class BlocklistData
    with _$BlocklistData
    implements Insertable<BlocklistData> {
  const factory BlocklistData({
    required String jid,
    required DateTime blockedAt,
  }) = _BlocklistData;

  const BlocklistData._();

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) => {
    'jid': Variable<String>(jid),
    'blocked_at': Variable<DateTime>(blockedAt),
  };
}

@UseRowClass(BlocklistData)
class Blocklist extends Table {
  TextColumn get jid => text()();

  DateTimeColumn get blockedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  @override
  Set<Column> get primaryKey => {jid};
}

@Freezed(toJson: false, fromJson: false)
sealed class EmailBlocklistEntry
    with _$EmailBlocklistEntry
    implements Insertable<EmailBlocklistEntry> {
  const factory EmailBlocklistEntry({
    required String ruleId,
    required DateTime blockedAt,
    @Default(0) int blockedMessageCount,
    DateTime? lastBlockedMessageAt,
    String? sourceId,
  }) = _EmailBlocklistEntry;

  const EmailBlocklistEntry._();

  EmailBlockRule get rule =>
      EmailBlockRule.fromId(ruleId) ??
      (throw StateError('Invalid email block rule identity.'));

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{
      'address': Variable<String>(ruleId),
      'blocked_at': Variable<DateTime>(blockedAt),
      'blocked_message_count': Variable<int>(blockedMessageCount),
    };
    if (lastBlockedMessageAt != null) {
      map['last_blocked_message_at'] = Variable<DateTime>(lastBlockedMessageAt);
    }
    if (sourceId != null) {
      map['source_id'] = Variable<String>(sourceId!);
    }
    return map;
  }
}

typedef AddressBlockEntry = EmailBlocklistEntry;

@UseRowClass(EmailBlocklistEntry)
class EmailBlocklist extends Table {
  TextColumn get ruleId => text().named('address')();

  DateTimeColumn get blockedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  IntColumn get blockedMessageCount =>
      integer().withDefault(const Constant(0))();

  DateTimeColumn get lastBlockedMessageAt => dateTime().nullable()();

  TextColumn get sourceId => text().nullable()();

  @override
  Set<Column> get primaryKey => {ruleId};
}

class EmailBlockRetractions extends Table {
  TextColumn get address => text()();
  TextColumn get revision => text()();
  @override
  Set<Column> get primaryKey => {address};
}

@Freezed(toJson: false, fromJson: false)
sealed class EmailSpamEntry
    with _$EmailSpamEntry
    implements Insertable<EmailSpamEntry> {
  const factory EmailSpamEntry({
    required String address,
    required DateTime flaggedAt,
    String? sourceId,
  }) = _EmailSpamEntry;

  const EmailSpamEntry._();

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) => {
    'address': Variable<String>(address),
    'flagged_at': Variable<DateTime>(flaggedAt),
    if (sourceId != null) 'source_id': Variable<String>(sourceId!),
  };
}

typedef SpamEntry = EmailSpamEntry;

@UseRowClass(EmailSpamEntry)
class EmailSpamlist extends Table {
  TextColumn get address => text()();

  DateTimeColumn get flaggedAt =>
      dateTime().clientDefault(() => DateTime.timestamp())();

  TextColumn get sourceId => text().nullable()();

  @override
  Set<Column> get primaryKey => {address};
}
