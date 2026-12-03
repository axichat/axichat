// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/xmpp/xmpp_service.dart';

enum XmppEndpointSecurity {
  startTls,
  directTls;

  String get wireName => switch (this) {
    XmppEndpointSecurity.startTls => 'startTls',
    XmppEndpointSecurity.directTls => 'directTls',
  };

  static XmppEndpointSecurity fromWireName(String value) => switch (value) {
    'startTls' => XmppEndpointSecurity.startTls,
    'directTls' => XmppEndpointSecurity.directTls,
    _ => throw FormatException('Unknown XMPP endpoint security mode.'),
  };
}

final class XmppEndpoint {
  const XmppEndpoint({
    required this.host,
    required this.port,
    required this.security,
  });

  final String host;
  final int port;
  final XmppEndpointSecurity security;

  Map<String, Object> toWire() => <String, Object>{
    'host': host,
    'port': port,
    'security': security.wireName,
  };

  factory XmppEndpoint.fromWire(Object? value) {
    if (value is! Map) {
      throw const FormatException('Expected an XMPP endpoint map.');
    }
    final host = value['host'];
    final port = value['port'];
    final security = value['security'];
    if (host is! String ||
        host.trim().isEmpty ||
        port is! int ||
        port < 1 ||
        port > 65535 ||
        security is! String) {
      throw const FormatException('Invalid XMPP endpoint.');
    }
    return XmppEndpoint(
      host: xmppDomainToAscii(host),
      port: port,
      security: XmppEndpointSecurity.fromWireName(security),
    );
  }
}

String encodeXmppEndpoints(List<XmppEndpoint> endpoints) => base64Url.encode(
  utf8.encode(
    jsonEncode(endpoints.map((endpoint) => endpoint.toWire()).toList()),
  ),
);

List<XmppEndpoint> decodeXmppEndpoints(String value) {
  final decoded = jsonDecode(utf8.decode(base64Url.decode(value)));
  if (decoded is! List) {
    throw const FormatException('Expected an XMPP endpoint list.');
  }
  return decoded.map(XmppEndpoint.fromWire).toList(growable: false);
}

final class XmppEndpointResolutionException implements Exception {
  const XmppEndpointResolutionException(this.message);

  final String message;

  @override
  String toString() => 'XmppEndpointResolutionException: $message';
}

final class _XmppSrvRecord {
  const _XmppSrvRecord({
    required this.target,
    required this.port,
    required this.priority,
    required this.weight,
    required this.security,
  });

  final String target;
  final int port;
  final int priority;
  final int weight;
  final XmppEndpointSecurity security;
}

Future<List<XmppEndpoint>> resolveXmppEndpoints(
  String domain, {
  String? host,
  int? port,
  XmppEndpointSecurity explicitEndpointSecurity = XmppEndpointSecurity.startTls,
}) async {
  late final String normalizedDomain;
  try {
    normalizedDomain = xmppDomainToAscii(domain);
  } on FormatException catch (error) {
    throw XmppEndpointResolutionException(error.message);
  }

  final normalizedHost = host?.trim();
  if (normalizedHost != null && normalizedHost.isNotEmpty) {
    final resolvedPort = port ?? EndpointConfig.defaultXmppPort;
    if (resolvedPort < 1 || resolvedPort > 65535) {
      throw const XmppEndpointResolutionException(
        'The explicit XMPP port is outside the valid range.',
      );
    }
    late final String endpointHost;
    try {
      endpointHost = normalizedHost.isNotEmpty == true
          ? xmppDomainToAscii(normalizedHost)
          : normalizedDomain;
    } on FormatException catch (error) {
      throw XmppEndpointResolutionException(error.message);
    }
    return <XmppEndpoint>[
      XmppEndpoint(
        host: endpointHost,
        port: resolvedPort,
        security: explicitEndpointSecurity,
      ),
    ];
  }

  late final List<List<Map<String, Object>>> answers;
  try {
    answers = await Future.wait(<Future<List<Map<String, Object>>>>[
      _lookupDnsRecords('_xmpps-client._tcp.$normalizedDomain'),
      _lookupDnsRecords('_xmpp-client._tcp.$normalizedDomain'),
    ]);
  } on FormatException catch (error) {
    throw XmppEndpointResolutionException(error.message);
  }

  late final List<_XmppSrvRecord> directRecords;
  late final List<_XmppSrvRecord> startTlsRecords;
  try {
    directRecords = _srvRecordsFromWire(
      answers[0],
      XmppEndpointSecurity.directTls,
    );
    startTlsRecords = _srvRecordsFromWire(
      answers[1],
      XmppEndpointSecurity.startTls,
    );
  } on FormatException catch (error) {
    throw XmppEndpointResolutionException(error.message);
  }
  final directTlsUnavailable = directRecords.any(
    (record) => record.target == '.',
  );
  final startTlsUnavailable = startTlsRecords.any(
    (record) => record.target == '.',
  );
  final records = <_XmppSrvRecord>[
    if (!directTlsUnavailable)
      ...directRecords.where((record) => record.target != '.'),
    if (!startTlsUnavailable)
      ...startTlsRecords.where((record) => record.target != '.'),
  ];

  if (records.isEmpty) {
    if (directTlsUnavailable || startTlsUnavailable) {
      return const <XmppEndpoint>[];
    }
    return <XmppEndpoint>[
      XmppEndpoint(
        host: normalizedDomain,
        port: EndpointConfig.defaultXmppPort,
        security: XmppEndpointSecurity.startTls,
      ),
    ];
  }

  return _orderSrvRecords(records)
      .map(
        (record) => XmppEndpoint(
          host: record.target,
          port: record.port,
          security: record.security,
        ),
      )
      .toList(growable: false);
}

List<_XmppSrvRecord> _srvRecordsFromWire(
  List<Map<String, Object>> values,
  XmppEndpointSecurity security,
) => values
    .map((value) {
      final target = value['target'];
      final port = value['port'];
      final priority = value['priority'];
      final weight = value['weight'];
      if (target is! String ||
          port is! int ||
          priority is! int ||
          weight is! int ||
          port < 0 ||
          port > 65535 ||
          priority < 0 ||
          priority > 65535 ||
          weight < 0 ||
          weight > 65535) {
        throw const FormatException('Invalid native DNS SRV result.');
      }
      final normalizedTarget = _normalizeSrvTarget(target);
      if (normalizedTarget != '.' && (normalizedTarget.isEmpty || port == 0)) {
        throw const FormatException('Invalid DNS SRV endpoint.');
      }
      return _XmppSrvRecord(
        target: normalizedTarget,
        port: port,
        priority: priority,
        weight: weight,
        security: security,
      );
    })
    .toList(growable: false);

String _normalizeSrvTarget(String target) {
  final normalized = target.trim().toLowerCase();
  if (normalized == '.') return normalized;
  var end = normalized.length;
  while (end > 0 && normalized.codeUnitAt(end - 1) == 46) {
    end -= 1;
  }
  return xmppDomainToAscii(normalized.substring(0, end));
}

List<_XmppSrvRecord> _orderSrvRecords(List<_XmppSrvRecord> records) {
  final priorities = records.map((record) => record.priority).toSet().toList()
    ..sort();
  final random = math.Random.secure();
  final ordered = <_XmppSrvRecord>[];
  for (final priority in priorities) {
    ordered
      ..addAll(
        _weightedSrvOrder(
          records.where(
            (record) =>
                record.priority == priority &&
                record.security == XmppEndpointSecurity.directTls,
          ),
          random,
        ),
      )
      ..addAll(
        _weightedSrvOrder(
          records.where(
            (record) =>
                record.priority == priority &&
                record.security == XmppEndpointSecurity.startTls,
          ),
          random,
        ),
      );
  }
  return ordered;
}

List<_XmppSrvRecord> _weightedSrvOrder(
  Iterable<_XmppSrvRecord> records,
  math.Random random,
) {
  final remaining = records.toList();
  final ordered = <_XmppSrvRecord>[];
  while (remaining.isNotEmpty) {
    remaining.sort((first, second) {
      if (first.weight == 0 && second.weight != 0) return -1;
      if (first.weight != 0 && second.weight == 0) return 1;
      return 0;
    });
    final weightSum = remaining.fold<int>(
      0,
      (sum, record) => sum + record.weight,
    );
    final selectedWeight = random.nextInt(weightSum + 1);
    var runningWeight = 0;
    var selectedIndex = remaining.length - 1;
    for (var index = 0; index < remaining.length; index += 1) {
      runningWeight += remaining[index].weight;
      if (runningWeight >= selectedWeight) {
        selectedIndex = index;
        break;
      }
    }
    ordered.add(remaining.removeAt(selectedIndex));
  }
  return ordered;
}

Future<MessageTransport?> lookupRecipientDomainTransport(String domain) async =>
    (await lookupRecipientDomainTransports(domain)).singleOrNull;

Future<Set<MessageTransport>> lookupRecipientDomainTransports(
  String domain,
) async {
  try {
    final name = xmppDomainToAscii(domain);
    if (!name.contains('.') || InternetAddress.tryParse(name) != null) {
      return {};
    }
    final records = await Future.wait([
      Isolate.run(() => _lookupDnsRecordsSynchronously(name, 15)),
      Isolate.run(
        () => _lookupDnsRecordsSynchronously('_xmpp-server._tcp.$name', 33),
      ),
      Isolate.run(
        () => _lookupDnsRecordsSynchronously('_xmpps-server._tcp.$name', 33),
      ),
    ]).timeout(const Duration(seconds: 5));
    bool advertised(List<Map<String, Object>> answers) => answers.any((answer) {
      final target = answer['target'];
      return target is String && target.isNotEmpty && target != '.';
    });
    return {
      if (advertised(records.first)) MessageTransport.email,
      if (records.skip(1).any(advertised)) MessageTransport.xmpp,
    };
  } on XmppEndpointResolutionException {
    return {};
  } on ArgumentError {
    return {};
  } on UnsupportedError {
    return {};
  } on FormatException {
    return {};
  } on TimeoutException {
    return {};
  }
}

Future<List<Map<String, Object>>> _lookupDnsRecords(
  String name, {
  int type = 33,
}) async {
  try {
    return await Isolate.run(() => _lookupDnsRecordsSynchronously(name, type));
  } on XmppEndpointResolutionException {
    return const <Map<String, Object>>[];
  } on ArgumentError {
    return const <Map<String, Object>>[];
  } on UnsupportedError {
    return const <Map<String, Object>>[];
  }
}

List<Map<String, Object>> _lookupDnsRecordsSynchronously(
  String name,
  int type,
) {
  if (Platform.isWindows) {
    return _lookupWindowsDnsRecords(name, type);
  }
  if (Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isLinux ||
      Platform.isMacOS) {
    return _lookupUnixDnsRecords(name, type);
  }
  throw XmppEndpointResolutionException(
    'Native SRV lookup is unavailable on ${Platform.operatingSystem}.',
  );
}

List<Map<String, Object>> _lookupUnixDnsRecords(String name, int type) {
  final libraries = _unixResolverLibraries();
  final resolver = libraries.resolver;
  final memory = libraries.memory;
  final malloc = memory
      .lookupFunction<
        Pointer<Void> Function(IntPtr),
        Pointer<Void> Function(int)
      >('malloc');
  final free = memory
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('free');
  final resQuery = resolver
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Int32, Int32, Pointer<Uint8>, Int32),
        int Function(Pointer<Uint8>, int, int, Pointer<Uint8>, int)
      >(Platform.isIOS || Platform.isMacOS ? 'res_9_query' : 'res_query');
  final nameBytes = utf8.encode(name);
  final nativeName = malloc(nameBytes.length + 1).cast<Uint8>();
  final answer = malloc(65535).cast<Uint8>();
  try {
    nativeName.asTypedList(nameBytes.length + 1)
      ..setRange(0, nameBytes.length, nameBytes)
      ..[nameBytes.length] = 0;
    final answerLength = resQuery(nativeName, 1, type, answer, 65535);
    if (answerLength > 65535) {
      throw const FormatException('Truncated DNS response.');
    }
    if (answerLength < 0) {
      final resolverError = _unixResolverError(libraries);
      if (resolverError == 1 || resolverError == 4) {
        return const <Map<String, Object>>[];
      }
      throw XmppEndpointResolutionException(
        'The OS resolver failed SRV lookup with h_errno=$resolverError.',
      );
    }
    return _parseDnsResponse(
      Uint8List.fromList(answer.asTypedList(answerLength)),
      type,
    );
  } finally {
    free(nativeName.cast<Void>());
    free(answer.cast<Void>());
  }
}

({DynamicLibrary resolver, DynamicLibrary memory}) _unixResolverLibraries() {
  if (Platform.isAndroid) {
    final libc = DynamicLibrary.open('libc.so');
    return (resolver: libc, memory: libc);
  }
  if (Platform.isLinux) {
    return (
      resolver: DynamicLibrary.open('libresolv.so.2'),
      memory: DynamicLibrary.open('libc.so.6'),
    );
  }
  if (Platform.isIOS || Platform.isMacOS) {
    return (
      resolver: DynamicLibrary.open('/usr/lib/libresolv.9.dylib'),
      memory: DynamicLibrary.process(),
    );
  }
  final process = DynamicLibrary.process();
  return (resolver: process, memory: process);
}

int _unixResolverError(
  ({DynamicLibrary resolver, DynamicLibrary memory}) libraries,
) {
  if (Platform.isAndroid) {
    final getError = libraries.memory
        .lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(
          '__get_h_errno',
        );
    return getError().value;
  }
  if (Platform.isLinux) {
    final getError = libraries.memory
        .lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(
          '__h_errno_location',
        );
    return getError().value;
  }
  return libraries.memory.lookup<Int32>('h_errno').value;
}

final class _WindowsDnsSrvData extends Struct {
  external Pointer<Uint16> target;

  @Uint16()
  external int priority;

  @Uint16()
  external int weight;

  @Uint16()
  external int port;

  @Uint16()
  external int padding;
}

final class _WindowsDnsRecord extends Struct {
  external Pointer<_WindowsDnsRecord> next;
  external Pointer<Uint16> name;

  @Uint16()
  external int type;

  @Uint16()
  external int dataLength;

  @Uint32()
  external int flags;

  @Uint32()
  external int ttl;

  @Uint32()
  external int reserved;

  external _WindowsDnsSrvData srv;
}

List<Map<String, Object>> _lookupWindowsDnsRecords(String name, int type) {
  final dnsApi = DynamicLibrary.open('dnsapi.dll');
  final runtime = DynamicLibrary.open('msvcrt.dll');
  final malloc = runtime
      .lookupFunction<
        Pointer<Void> Function(IntPtr),
        Pointer<Void> Function(int)
      >('malloc');
  final free = runtime
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('free');
  final dnsQuery = dnsApi
      .lookupFunction<
        Int32 Function(
          Pointer<Uint16>,
          Uint16,
          Uint32,
          Pointer<Void>,
          Pointer<Pointer<_WindowsDnsRecord>>,
          Pointer<Pointer<Void>>,
        ),
        int Function(
          Pointer<Uint16>,
          int,
          int,
          Pointer<Void>,
          Pointer<Pointer<_WindowsDnsRecord>>,
          Pointer<Pointer<Void>>,
        )
      >('DnsQuery_W');
  final freeRecords = dnsApi
      .lookupFunction<
        Void Function(Pointer<_WindowsDnsRecord>, Int32),
        void Function(Pointer<_WindowsDnsRecord>, int)
      >('DnsRecordListFree');
  final nameUnits = name.codeUnits;
  final nativeName = malloc(
    (nameUnits.length + 1) * sizeOf<Uint16>(),
  ).cast<Uint16>();
  final resultHolder = malloc(
    sizeOf<Pointer<Void>>(),
  ).cast<Pointer<_WindowsDnsRecord>>();
  resultHolder.value = nullptr;
  try {
    nativeName.asTypedList(nameUnits.length + 1)
      ..setRange(0, nameUnits.length, nameUnits)
      ..[nameUnits.length] = 0;
    final status = dnsQuery(
      nativeName,
      type,
      0,
      nullptr,
      resultHolder,
      nullptr,
    );
    if (status == 9003 || status == 9501) {
      return const <Map<String, Object>>[];
    }
    if (status != 0) {
      throw XmppEndpointResolutionException(
        'The Windows resolver failed SRV lookup with status=$status.',
      );
    }
    final records = <Map<String, Object>>[];
    var record = resultHolder.value;
    while (record.address != 0) {
      if (record.ref.type == type) {
        final target = record.ref.srv.target;
        if (target.address == 0) {
          throw const FormatException('DNS SRV target is null.');
        }
        records.add(<String, Object>{
          'target': _stringFromNativeUtf16(target),
          if (type == 33) ...{
            'port': record.ref.srv.port,
            'priority': record.ref.srv.priority,
            'weight': record.ref.srv.weight,
          },
        });
      }
      record = record.ref.next;
    }
    return records;
  } finally {
    if (resultHolder.value.address != 0) {
      freeRecords(resultHolder.value, 1);
    }
    free(nativeName.cast<Void>());
    free(resultHolder.cast<Void>());
  }
}

String _stringFromNativeUtf16(Pointer<Uint16> value) {
  var length = 0;
  while (value[length] != 0) {
    length += 1;
  }
  return String.fromCharCodes(value.asTypedList(length));
}

List<Map<String, Object>> _parseDnsResponse(
  Uint8List packet,
  int requestedType,
) {
  if (packet.length < 12) {
    throw const FormatException('Truncated DNS response.');
  }
  final responseCode = packet[3] & 15;
  if (responseCode == 3) {
    return const <Map<String, Object>>[];
  }
  if (responseCode != 0) {
    throw FormatException('DNS response failed with rcode=$responseCode.');
  }
  final questionCount = _dnsUint16(packet, 4);
  final answerCount = _dnsUint16(packet, 6);
  var offset = 12;
  for (var index = 0; index < questionCount; index += 1) {
    offset = _skipDnsName(packet, offset);
    _requireDnsBytes(packet, offset, 4);
    offset += 4;
  }
  final records = <Map<String, Object>>[];
  for (var index = 0; index < answerCount; index += 1) {
    offset = _skipDnsName(packet, offset);
    _requireDnsBytes(packet, offset, 10);
    final type = _dnsUint16(packet, offset);
    final dnsClass = _dnsUint16(packet, offset + 2);
    final dataLength = _dnsUint16(packet, offset + 8);
    offset += 10;
    final dataEnd = offset + dataLength;
    _requireDnsBytes(packet, offset, dataLength);
    if (type == requestedType && dnsClass == 1 && type == 15) {
      if (dataLength < 3) {
        throw const FormatException('Truncated DNS MX record.');
      }
      final target = _readDnsName(packet, offset + 2);
      if (target.nextOffset != dataEnd) {
        throw const FormatException('Invalid DNS MX target length.');
      }
      records.add({'target': target.name});
    } else if (type == requestedType && dnsClass == 1 && type == 33) {
      if (dataLength < 7) {
        throw const FormatException('Truncated DNS SRV record.');
      }
      final target = _readDnsName(packet, offset + 6);
      if (target.nextOffset != dataEnd) {
        throw const FormatException('Invalid DNS SRV target length.');
      }
      records.add(<String, Object>{
        'target': target.name,
        'port': _dnsUint16(packet, offset + 4),
        'priority': _dnsUint16(packet, offset),
        'weight': _dnsUint16(packet, offset + 2),
      });
    }
    offset = dataEnd;
  }
  return records;
}

int _dnsUint16(Uint8List packet, int offset) {
  _requireDnsBytes(packet, offset, 2);
  return packet[offset] << 8 | packet[offset + 1];
}

void _requireDnsBytes(Uint8List packet, int offset, int length) {
  if (offset < 0 || length < 0 || offset + length > packet.length) {
    throw const FormatException('Truncated DNS response.');
  }
}

int _skipDnsName(Uint8List packet, int offset) =>
    _readDnsName(packet, offset).nextOffset;

({String name, int nextOffset}) _readDnsName(Uint8List packet, int offset) {
  final labels = <String>[];
  var cursor = offset;
  var nextOffset = offset;
  var followedPointer = false;
  final visitedOffsets = <int>{};
  while (true) {
    _requireDnsBytes(packet, cursor, 1);
    if (!visitedOffsets.add(cursor)) {
      throw const FormatException('Cyclic DNS name compression pointer.');
    }
    final length = packet[cursor];
    if (length == 0) {
      if (!followedPointer) nextOffset = cursor + 1;
      break;
    }
    if (length & 192 == 192) {
      _requireDnsBytes(packet, cursor, 2);
      final pointer = (length & 63) << 8 | packet[cursor + 1];
      if (!followedPointer) nextOffset = cursor + 2;
      cursor = pointer;
      followedPointer = true;
      continue;
    }
    if (length & 192 != 0 || length > 63) {
      throw const FormatException('Invalid DNS label length.');
    }
    final labelStart = cursor + 1;
    _requireDnsBytes(packet, labelStart, length);
    labels.add(ascii.decode(packet.sublist(labelStart, labelStart + length)));
    cursor = labelStart + length;
    if (!followedPointer) nextOffset = cursor;
  }
  return (
    name: labels.isEmpty ? '.' : '${labels.join('.')}.',
    nextOffset: nextOffset,
  );
}
