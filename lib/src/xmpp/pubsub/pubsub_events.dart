// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:logging/logging.dart';
import 'package:moxxmpp/moxxmpp.dart' as mox;

final class PubSubItemsRefreshedEvent extends mox.XmppEvent {
  PubSubItemsRefreshedEvent({required this.from, required this.node});

  final mox.JID from;
  final String node;
}

final class PubSubSubscriptionChangedEvent extends mox.XmppEvent {
  PubSubSubscriptionChangedEvent({
    required this.from,
    required this.node,
    required this.subscriberJid,
    required this.state,
    this.subId,
  });

  final mox.JID from;
  final String node;
  final String? subscriberJid;
  final mox.SubscriptionState state;
  final String? subId;
}

final class PubSubSubscriptionConfigChangedEvent extends mox.XmppEvent {
  PubSubSubscriptionConfigChangedEvent({
    required this.from,
    required this.node,
    this.dataForm,
  });

  final mox.JID from;
  final String node;
  final mox.XMLNode? dataForm;
}

extension PubSubPepItemAuthorization on mox.PubSubItem {
  bool hasValidOwnerPublisher(mox.JID owner) {
    final jid = publisher;
    return jid == null ||
        (jid == jid.trim() &&
            validatedBareAddress(jid) == owner.toBare().toString());
  }
}

extension PubSubPepNotificationAuthorization on mox.PubSubNotificationEvent {
  bool isFromPepOwner(mox.JID owner) =>
      isOwnPepEventOrigin(from, owner) && item.hasValidOwnerPublisher(owner);
}

extension PubSubPepRetractionAuthorization on mox.PubSubItemsRetractedEvent {
  bool isFromPepOwner(mox.JID owner) => isOwnPepEventOrigin(from, owner);
}

bool isOwnPepEventOrigin(String from, mox.JID owner) {
  if (from.isEmpty || from == owner.toBare().toString()) return true;
  Logger(
    'PubSubManager',
  ).warning('Ignoring private PEP event from a different JID.');
  return false;
}
