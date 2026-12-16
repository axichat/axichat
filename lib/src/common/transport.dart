// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/endpoint_config.dart';
import 'package:axichat/src/localization/app_localizations.dart';

enum MessageTransport { xmpp, email }

bool hasXmppRecipientResource(String? address) =>
    (parseJid(address)?.resource.isNotEmpty ?? false) &&
    validatedEmailAddress(address) == null;

enum RecipientDeliveryMode {
  email,
  xmpp,
  mixed;

  MessageTransport? get transport => switch (this) {
    email => MessageTransport.email,
    xmpp => MessageTransport.xmpp,
    mixed => null,
  };

  String label(AppLocalizations l10n) =>
      transport?.protocolLabel(l10n) ?? l10n.recipientTransportsMixed;

  static Set<RecipientDeliveryMode> availableFor(EndpointConfig endpoint) => {
    if (endpoint.smtpEnabled) email,
    if (endpoint.xmppEnabled) xmpp,
    if (endpoint.smtpEnabled && endpoint.xmppEnabled) mixed,
  };

  static RecipientDeliveryMode? forTransports(Set<MessageTransport> methods) =>
      switch (methods.length) {
        0 => null,
        1 => methods.single.isEmail ? email : xmpp,
        _ => mixed,
      };
}

extension RecipientTransportHeading on Set<MessageTransport> {
  String recipientsHeading(AppLocalizations l10n) => switch (length) {
    0 => l10n.emailRecipientTo,
    1 => '${l10n.emailRecipientTo} · ${single.protocolLabel(l10n)}',
    _ => '${l10n.emailRecipientTo} · ${l10n.recipientTransportsMixed}',
  };
}

const String _messageTransportXmppWireValue = 'xmpp';
const String _messageTransportEmailWireValue = 'email';

final class RecipientTransportOptions {
  RecipientTransportOptions(
    String address,
    EndpointConfig endpoint,
    Set<MessageTransport> known, {
    Iterable<String> domainHints = const [],
  }) : available = {
         if (endpoint.smtpEnabled &&
             MessageTransport.email.acceptsRecipientAddress(address))
           MessageTransport.email,
         if (endpoint.xmppEnabled &&
             MessageTransport.xmpp.acceptsRecipientAddress(address))
           MessageTransport.xmpp,
       },
       known = known.isNotEmpty
           ? known
           : {
               ?hintTransportForAddress(
                 address,
                 xmppDomainHints: {endpoint.domain, ...domainHints},
               ),
             };

  final Set<MessageTransport> available;
  final Set<MessageTransport> known;

  static bool isRecipientAddress(String address) => MessageTransport.values.any(
    (method) => method.acceptsRecipientAddress(address),
  );

  MessageTransport? get suggested => known.length == 1 ? known.single : null;
  MessageTransport? get automatic {
    if (suggested case final hint?) {
      return available.contains(hint) ? hint : null;
    }
    return available.length == 1 ? available.single : null;
  }
}

extension MessageTransportDisplay on MessageTransport {
  String deliveryFailureText(AppLocalizations l10n, String body) {
    final label = isEmail
        ? l10n.chatEmailDeliveryFailed
        : l10n.chatXmppDeliveryFailed;
    return body.isEmpty ? label : l10n.chatMessageErrorWithBody(label, body);
  }

  String protocolLabel(AppLocalizations l10n) =>
      isEmail ? l10n.sessionCapabilityEmail : label;

  String menuLabel(AppLocalizations l10n) => switch (this) {
    MessageTransport.xmpp => l10n.sessionCapabilityChat,
    MessageTransport.email => l10n.sessionCapabilityEmail,
  };

  String get label => switch (this) {
    MessageTransport.xmpp => 'XMPP',
    MessageTransport.email => 'Email',
  };
}

extension MessageTransportBehavior on MessageTransport {
  bool get isXmpp => this == MessageTransport.xmpp;

  bool get isEmail => this == MessageTransport.email;

  bool acceptsRecipientAddress(String address) => switch (this) {
    MessageTransport.xmpp => validatedAccountAddress(address) != null,
    MessageTransport.email => validatedEmailAddress(address) != null,
  };

  String? validatedAddress(String? address) => switch (this) {
    MessageTransport.xmpp =>
      addressAutocompleteParts(address)?.localPart.contains('/') == true ||
              validatedEmailAddress(address) != null &&
                  !sameNormalizedAddressValue(
                    validatedBareAddress(address),
                    address,
                  )
          ? null
          : validatedBareAddress(address),
    MessageTransport.email => validatedEmailAddress(address),
  };

  String? addressKey(String? address) =>
      validatedAddress(address)?.toLowerCase();
}

extension MessageTransportCodec on MessageTransport {
  String get wireValue => switch (this) {
    MessageTransport.xmpp => _messageTransportXmppWireValue,
    MessageTransport.email => _messageTransportEmailWireValue,
  };

  static MessageTransport fromWireValue(String value) {
    final normalized = value.trim().toLowerCase();
    return switch (normalized) {
      _messageTransportEmailWireValue => MessageTransport.email,
      _ => MessageTransport.xmpp,
    };
  }

  static MessageTransport? tryFromWireValue(Object? value) {
    if (value is! String) {
      return null;
    }
    return switch (value.trim().toLowerCase()) {
      _messageTransportXmppWireValue => MessageTransport.xmpp,
      _messageTransportEmailWireValue => MessageTransport.email,
      _ => null,
    };
  }
}

const Set<String> _emailDomainHints = <String>{
  'gmail.com',
  'outlook.com',
  'hotmail.com',
  'yahoo.com',
  'aol.com',
  'icloud.com',
  'me.com',
  'mac.com',
  'live.com',
  'msn.com',
  'protonmail.com',
  'proton.me',
  'tuta.com',
  'tutanota.com',
  'fastmail.com',
  'hey.com',
  'mail.com',
  'zoho.com',
  'gmx.com',
};

const List<String> xmppAddressDomainHints = <String>[
  EndpointConfig.defaultDomain,
  'conversations.im',
  'disroot.org',
  'jabber.org',
];

Set<String> knownMessageTransportDomainHints({
  Iterable<String> xmppDomainHints = const <String>[],
}) {
  return <String>{
    EndpointConfig.defaultDomain,
    ..._emailDomainHints,
    ...xmppAddressDomainHints,
    ..._normalizedHintDomains(xmppDomainHints),
  };
}

MessageTransport? hintTransportForAddress(
  String? address, {
  Iterable<String> xmppDomainHints = const <String>[],
}) {
  final domain = _hintDomainForAddress(address);
  if (domain == null || domain.isEmpty) {
    return null;
  }
  if (MessageTransport.xmpp.validatedAddress(address) == null &&
      MessageTransport.email.validatedAddress(address) != null) {
    return MessageTransport.email;
  }
  final extraXmppDomainHints = _normalizedHintDomains(xmppDomainHints);
  if (_matchesHintedDomain(domain, extraXmppDomainHints)) {
    return MessageTransport.xmpp;
  }
  if (_matchesHintedDomain(domain, _emailDomainHints)) {
    return MessageTransport.email;
  }
  if (_matchesHintedDomain(domain, xmppAddressDomainHints)) {
    return MessageTransport.xmpp;
  }
  return null;
}

String? _hintDomainForAddress(String? address) {
  final String? domain;
  if (validatedEmailAddress(address) != null) {
    domain = addressAutocompleteParts(address)?.domainPart.toLowerCase();
  } else {
    domain = addressDomainPart(bareAddress(address))?.trim().toLowerCase();
  }
  if (domain == null || domain.isEmpty) {
    return null;
  }
  return domain.endsWith('.') ? domain.substring(0, domain.length - 1) : domain;
}

Set<String> _normalizedHintDomains(Iterable<String> domains) {
  final normalized = <String>{};
  for (final domain in domains) {
    final trimmed = domain.trim().toLowerCase();
    if (trimmed.isEmpty) {
      continue;
    }
    normalized.add(
      trimmed.endsWith('.')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed,
    );
  }
  return normalized;
}

bool _matchesHintedDomain(String domain, Iterable<String> hints) {
  for (final hint in hints) {
    if (domain == hint || domain.endsWith('.$hint')) {
      return true;
    }
  }
  return false;
}
