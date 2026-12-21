import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'delta.dart';
import 'src/bindings.dart';

const int _zeroValue = 0;
const String _deltaSendTextOperation = 'send text message';
const String _deltaSendAttachmentOperation = 'send attachment';
const String _deltaSendFileOperation = 'send file message';
const String _deltaSendQuotedOperation = 'send quoted message';
const String _deltaMessageAllocationError = 'Failed to allocate Delta message';
const String _deltaUnsupportedConfigKeyMessage = 'Invalid config key';

typedef DeltaBackgroundFetchRunner = Future<bool> Function({
  required int accountsAddress,
  required int timeoutSeconds,
});

typedef DeltaContextBackgroundFetchRunner = Future<bool> Function({
  required int contextAddress,
  required int timeoutSeconds,
});

List<String> parseDeltaMailboxList(String value) {
  if (value.contains('\u0000')) {
    throw const FormatException('Invalid mailbox list.');
  }
  final parse = loadDeltaLibrary().lookupFunction<
      ffi.Pointer<ffi.Char> Function(ffi.Pointer<ffi.Char>),
      ffi.Pointer<ffi.Char> Function(
          ffi.Pointer<ffi.Char>)>('axichat_dc_parse_mailbox_list');
  final raw = _withCString(value, (ptr) => _takeString(parse(ptr)));
  if (raw == null) throw const FormatException('Invalid mailbox list.');
  return (jsonDecode(raw) as List).cast<String>();
}

class DeltaSafe {
  DeltaSafe({
    DeltaChatBindings? bindings,
    DeltaBackgroundFetchRunner? backgroundFetchRunner,
    DeltaContextBackgroundFetchRunner? contextBackgroundFetchRunner,
    this._onShutdownProgress,
  })  : _bindings = bindings ?? deltaBindings,
        _accountsFinalizer = bindings == null ? _nativeAccountsFinalizer : null,
        _contextFinalizer = bindings == null ? _nativeContextFinalizer : null,
        _contextReferenceFinalizer =
            bindings == null ? _nativeContextReferenceFinalizer : null,
        _backgroundFetchRunner =
            backgroundFetchRunner ?? _runNativeAccountsBackgroundFetch,
        _contextBackgroundFetchRunner =
            contextBackgroundFetchRunner ?? _runNativeContextBackgroundFetch;

  final DeltaChatBindings _bindings;
  static final _nativeAccountsFinalizer = ffi.NativeFinalizer(
    loadDeltaLibrary()
        .lookup<ffi.NativeFinalizerFunction>('axichat_dc_accounts_finalize'),
  );
  static final _nativeContextFinalizer = ffi.NativeFinalizer(
    loadDeltaLibrary()
        .lookup<ffi.NativeFinalizerFunction>('axichat_dc_context_finalize'),
  );
  static final _nativeContextReferenceFinalizer = ffi.NativeFinalizer(
    loadDeltaLibrary()
        .lookup<ffi.NativeFinalizerFunction>('axichat_dc_context_release'),
  );
  final ffi.NativeFinalizer? _accountsFinalizer;
  final ffi.NativeFinalizer? _contextFinalizer;
  final ffi.NativeFinalizer? _contextReferenceFinalizer;
  final DeltaBackgroundFetchRunner _backgroundFetchRunner;
  final DeltaContextBackgroundFetchRunner _contextBackgroundFetchRunner;
  final void Function(String phase)? _onShutdownProgress;

  Future<DeltaContextHandle> createContext({
    required String databasePath,
    String osName = 'dart',
    String? blobDirectoryPath,
  }) async {
    final ctx = _withCString(databasePath, (dbPtr) {
      if (blobDirectoryPath != null) {
        // Recent deltachat-ffi versions manage blob storage internally and no
        // longer accept a custom directory. Provide a null pointer so the C
        // API can choose its own location. Retaining the parameter keeps
        // compatibility with older call sites.
      }
      try {
        return _bindings.dc_context_new_closed(dbPtr);
      } on Object catch (error) {
        if (error is! ArgumentError && error is! UnsupportedError) {
          rethrow;
        }
        return _withCString(osName, (osPtr) {
          return _bindings.dc_context_new(osPtr, dbPtr, ffi.nullptr);
        });
      }
    });

    if (ctx == ffi.nullptr) {
      throw const DeltaAllocationException(
        'Failed to allocate Delta Chat context',
      );
    }

    return DeltaContextHandle._owned(
      _bindings,
      ctx,
      finalizer: _contextFinalizer,
      contextBackgroundFetchRunner: _contextBackgroundFetchRunner,
      onShutdownProgress: _onShutdownProgress,
    );
  }

  Future<DeltaAccountsHandle> createAccounts({
    required String directory,
    bool writable = true,
  }) async {
    final accounts = _withCString(directory, (dirPtr) {
      return _bindings.dc_accounts_new(dirPtr, writable ? 1 : 0);
    });
    if (accounts == ffi.nullptr) {
      throw const DeltaAllocationException('Failed to allocate Delta accounts');
    }
    return DeltaAccountsHandle._(
      _bindings,
      accounts,
      finalizer: _accountsFinalizer,
      contextFinalizer: _contextReferenceFinalizer,
      backgroundFetchRunner: _backgroundFetchRunner,
      contextBackgroundFetchRunner: _contextBackgroundFetchRunner,
      onShutdownProgress: _onShutdownProgress,
    );
  }
}

Future<void> _nativeShutdownStep(String phase,
    Future<void> Function() operation, void Function(String)? progress) async {
  final elapsed = Stopwatch()..start();
  progress?.call('$phase started');
  try {
    await operation();
  } finally {
    progress?.call('$phase finished elapsedMs=${elapsed.elapsedMilliseconds}');
  }
}

enum _NativeOperation {
  contextBackgroundFetch(1),
  configure(2),
  startIo(3),
  stopIo(4),
  removeAccount(5),
  accountsBackgroundFetch(6),
  inboxHistory(7),
  retryAccountIo(11);

  const _NativeOperation(this.nativeValue);

  final int nativeValue;
}

Future<String> _runNativeOperation(
  int address,
  _NativeOperation operation, {
  required bool accounts,
  int argument = 0,
}) async {
  final prepare = loadDeltaLibrary().lookupFunction<
      ffi.Uint64 Function(ffi.Pointer<ffi.Void>, ffi.Int32, ffi.Uint64),
      int Function(ffi.Pointer<ffi.Void>, int, int)>(
    accounts
        ? 'axichat_dc_accounts_prepare_operation'
        : 'axichat_dc_context_prepare_operation',
  );
  final id = prepare(
    ffi.Pointer<ffi.Void>.fromAddress(address),
    operation.nativeValue,
    argument,
  );
  return _finishNativeOperation(id);
}

Future<String> _finishNativeOperation(int id) async {
  if (id == 0) {
    throw const DeltaOperationException('Could not prepare native operation');
  }
  try {
    final result = await _executeNativeOperation(id);
    if (result == null) {
      throw const DeltaOperationException('Missing native operation result');
    }
    return result;
  } finally {
    final discard = loadDeltaLibrary()
        .lookupFunction<ffi.Void Function(ffi.Uint64), void Function(int)>(
      'axichat_dc_discard_operation',
    );
    discard(id);
  }
}

Future<String?> _executeNativeOperation(int id) => Isolate.run(() {
      final bindings = DeltaChatBindings(loadDeltaLibrary());
      final run = loadDeltaLibrary().lookupFunction<
          ffi.Pointer<ffi.Char> Function(ffi.Uint64),
          ffi.Pointer<ffi.Char> Function(int)>(
        'axichat_dc_run_operation',
      );
      return _takeString(run(id), bindings: bindings);
    });

Future<bool> _runNativeBooleanOperation(
  int address,
  _NativeOperation operation, {
  required bool accounts,
  required int argument,
}) async =>
    switch (await _runNativeOperation(
      address,
      operation,
      accounts: accounts,
      argument: argument,
    )) {
      '1' => true,
      '0' => false,
      final error => throw DeltaOperationException(error),
    };

Future<bool> _runNativeAccountsBackgroundFetch({
  required int accountsAddress,
  required int timeoutSeconds,
}) =>
    _runNativeBooleanOperation(
      accountsAddress,
      _NativeOperation.accountsBackgroundFetch,
      accounts: true,
      argument: timeoutSeconds,
    );

Future<bool> _runNativeContextBackgroundFetch({
  required int contextAddress,
  required int timeoutSeconds,
}) =>
    _runNativeBooleanOperation(
      contextAddress,
      _NativeOperation.contextBackgroundFetch,
      accounts: false,
      argument: timeoutSeconds,
    );

Future<void> _runNativeConfiguration(int contextAddress,
    {required int session, required String account}) async {
  final error = await _runNativeOperation(
    contextAddress,
    _NativeOperation.configure,
    accounts: false,
  );
  if (error.isNotEmpty) {
    final exception = DeltaOperationException(error);
    final evidence = exception.authenticationEvidence;
    if (evidence != null &&
        (evidence.session != session || evidence.account != account)) {
      throw const DeltaStateException(
          'Authentication evidence does not match its configuration attempt');
    }
    throw exception;
  }
}

Future<bool> _runNativeAccountRemoval(int accountsAddress, int accountId) =>
    _runNativeBooleanOperation(
      accountsAddress,
      _NativeOperation.removeAccount,
      accounts: true,
      argument: accountId,
    );

Future<void> _runNativeIo(int address,
    {required bool accounts, required bool start}) async {
  final error = await _runNativeOperation(
    address,
    start ? _NativeOperation.startIo : _NativeOperation.stopIo,
    accounts: accounts,
  );
  if (error.isNotEmpty) throw DeltaOperationException(error);
}

typedef _DcGetConfigNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<dc_context_t>,
  ffi.Pointer<ffi.Char>,
);

typedef _DcGetConfigDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<dc_context_t>,
  ffi.Pointer<ffi.Char>,
);

typedef _DcGetConnectivityHtmlNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>);

typedef _DcGetConnectivityHtmlDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>);

typedef _DcGetMsgMimeHeadersNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _DcGetMsgMimeHeadersDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _DcGetMsgInfoNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _DcGetMsgInfoDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _AxichatDcGetMsgRfc724MidNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _AxichatDcGetMsgRfc724MidDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _AxichatDcGetMsgIdsByRfc724MidNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _AxichatDcGetMsgIdsByRfc724MidDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _AxichatDcGetMsgDebugInfoNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _AxichatDcGetMsgDebugInfoDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _AxichatDcGetMsgRfc822BodyNative = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, ffi.Uint32);

typedef _AxichatDcGetMsgRfc822BodyDart = ffi.Pointer<ffi.Char> Function(
    ffi.Pointer<dc_context_t>, int);

typedef _DcChatGetContactIdNative = ffi.Uint32 Function(ffi.Pointer<dc_chat_t>);

typedef _DcChatGetContactIdDart = int Function(ffi.Pointer<dc_chat_t>);

typedef _DcChatBoolNative = ffi.Int Function(ffi.Pointer<dc_chat_t>);

typedef _DcChatBoolDart = int Function(ffi.Pointer<dc_chat_t>);

typedef _DcMsgGetInfoTypeNative = ffi.Int Function(ffi.Pointer<dc_msg_t>);

typedef _DcMsgGetInfoTypeDart = int Function(ffi.Pointer<dc_msg_t>);

typedef _DcGetOauth2UrlNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<dc_context_t>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

typedef _DcGetOauth2UrlDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<dc_context_t>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

final class _DeltaOptionalConfig {
  _DeltaOptionalConfig() : _getConfig = _loadGetConfig();

  final _DcGetConfigDart? _getConfig;

  static _DcGetConfigDart? _loadGetConfig() {
    try {
      final library = loadDeltaLibrary();
      final symbol = library.lookup<ffi.NativeFunction<_DcGetConfigNative>>(
        'dc_get_config',
      );
      return symbol.asFunction<_DcGetConfigDart>();
    } on Exception {
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    String key,
    DeltaChatBindings bindings,
  ) {
    final fn = _getConfig;
    if (fn == null) return null;
    final ptr = _withCString(key, (keyPtr) => fn(context, keyPtr));
    return _takeString(ptr, bindings: bindings);
  }
}

final _DeltaOptionalConfig _deltaOptionalConfig = _DeltaOptionalConfig();

final class _DeltaOptionalConnectivityHtml {
  _DeltaOptionalConnectivityHtml()
      : _getConnectivityHtml = _loadGetConnectivityHtml();

  final _DcGetConnectivityHtmlDart? _getConnectivityHtml;

  static _DcGetConnectivityHtmlDart? _loadGetConnectivityHtml() {
    final library = loadDeltaLibrary();
    const symbolName = 'dc_get_connectivity_html';
    if (!library.providesSymbol(symbolName)) {
      return null;
    }
    final symbol = library
        .lookup<ffi.NativeFunction<_DcGetConnectivityHtmlNative>>(symbolName);
    return symbol.asFunction<_DcGetConnectivityHtmlDart>();
  }

  String? read(ffi.Pointer<dc_context_t> context, DeltaChatBindings bindings) {
    final fn = _getConnectivityHtml;
    if (fn == null) return null;
    return _takeString(fn(context), bindings: bindings);
  }
}

final _DeltaOptionalConnectivityHtml _deltaOptionalConnectivityHtml =
    _DeltaOptionalConnectivityHtml();

final class _DeltaOptionalMimeHeaders {
  _DeltaOptionalMimeHeaders() : _getHeaders = _loadGetHeaders();

  final _DcGetMsgMimeHeadersDart? _getHeaders;

  static _DcGetMsgMimeHeadersDart? _loadGetHeaders() {
    try {
      final library = loadDeltaLibrary();
      final symbol =
          library.lookup<ffi.NativeFunction<_DcGetMsgMimeHeadersNative>>(
        'dc_get_msg_mime_headers',
      );
      return symbol.asFunction<_DcGetMsgMimeHeadersDart>();
    } on Exception {
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getHeaders;
    if (fn == null) return null;
    if (messageId <= _zeroValue) return null;
    final ptr = fn(context, messageId);
    return _takeString(ptr, bindings: bindings);
  }
}

final _DeltaOptionalMimeHeaders _deltaOptionalMimeHeaders =
    _DeltaOptionalMimeHeaders();

final class _DeltaOptionalMsgInfo {
  _DeltaOptionalMsgInfo() : _getInfo = _loadGetInfo();

  final _DcGetMsgInfoDart? _getInfo;

  bool get isAvailable => _getInfo != null;

  static _DcGetMsgInfoDart? _loadGetInfo() {
    try {
      final library = loadDeltaLibrary();
      final symbol = library.lookup<ffi.NativeFunction<_DcGetMsgInfoNative>>(
        'dc_get_msg_info',
      );
      return symbol.asFunction<_DcGetMsgInfoDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getInfo;
    if (fn == null) return null;
    if (messageId <= _zeroValue) return null;
    final ptr = fn(context, messageId);
    return _cleanString(_takeString(ptr, bindings: bindings));
  }
}

final _DeltaOptionalMsgInfo _deltaOptionalMsgInfo = _DeltaOptionalMsgInfo();

final class _DeltaOptionalMsgRfc724Mid {
  _DeltaOptionalMsgRfc724Mid() : _getRfc724Mid = _loadGetRfc724Mid();

  final _AxichatDcGetMsgRfc724MidDart? _getRfc724Mid;

  bool get isAvailable => _getRfc724Mid != null;

  static _AxichatDcGetMsgRfc724MidDart? _loadGetRfc724Mid() {
    try {
      final library = loadDeltaLibrary();
      final symbol =
          library.lookup<ffi.NativeFunction<_AxichatDcGetMsgRfc724MidNative>>(
        'axichat_dc_get_msg_rfc724_mid',
      );
      return symbol.asFunction<_AxichatDcGetMsgRfc724MidDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getRfc724Mid;
    if (fn == null) return null;
    if (messageId <= _zeroValue) return null;
    final ptr = fn(context, messageId);
    return _cleanString(_takeString(ptr, bindings: bindings));
  }
}

final _DeltaOptionalMsgRfc724Mid _deltaOptionalMsgRfc724Mid =
    _DeltaOptionalMsgRfc724Mid();

final class _DeltaOptionalMsgIdsByRfc724Mid {
  _DeltaOptionalMsgIdsByRfc724Mid() : _getMessageIds = _loadGetMessageIds();

  final _AxichatDcGetMsgIdsByRfc724MidDart? _getMessageIds;

  static _AxichatDcGetMsgIdsByRfc724MidDart? _loadGetMessageIds() {
    try {
      final library = loadDeltaLibrary();
      final symbol = library
          .lookup<ffi.NativeFunction<_AxichatDcGetMsgIdsByRfc724MidNative>>(
        'axichat_dc_get_msg_ids_by_rfc724_mid',
      );
      return symbol.asFunction<_AxichatDcGetMsgIdsByRfc724MidDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  List<int> read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getMessageIds;
    if (fn == null || messageId <= _zeroValue) {
      return const <int>[];
    }
    final raw = _cleanString(
      _takeString(fn(context, messageId), bindings: bindings),
    );
    if (raw == null || raw.isEmpty) {
      return const <int>[];
    }
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const <int>[];
    }
    final ids = <int>{};
    for (final value in decoded) {
      if (value is int && value > _zeroValue) {
        ids.add(value);
      }
    }
    return ids.toList(growable: false);
  }
}

final _DeltaOptionalMsgIdsByRfc724Mid _deltaOptionalMsgIdsByRfc724Mid =
    _DeltaOptionalMsgIdsByRfc724Mid();

final class _DeltaOptionalMsgDebugInfo {
  _DeltaOptionalMsgDebugInfo() : _getDebugInfo = _loadGetDebugInfo();

  final _AxichatDcGetMsgDebugInfoDart? _getDebugInfo;

  bool get isAvailable => _getDebugInfo != null;

  static _AxichatDcGetMsgDebugInfoDart? _loadGetDebugInfo() {
    try {
      final library = loadDeltaLibrary();
      final symbol =
          library.lookup<ffi.NativeFunction<_AxichatDcGetMsgDebugInfoNative>>(
        'axichat_dc_get_msg_debug_info',
      );
      return symbol.asFunction<_AxichatDcGetMsgDebugInfoDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getDebugInfo;
    if (fn == null || messageId <= _zeroValue) {
      return null;
    }
    return _cleanString(
      _takeString(fn(context, messageId), bindings: bindings),
    );
  }
}

final _DeltaOptionalMsgDebugInfo _deltaOptionalMsgDebugInfo =
    _DeltaOptionalMsgDebugInfo();

final class _DeltaOptionalMsgRfc822Body {
  _DeltaOptionalMsgRfc822Body() : _getRfc822Body = _loadGetRfc822Body();

  final _AxichatDcGetMsgRfc822BodyDart? _getRfc822Body;

  bool get isAvailable => _getRfc822Body != null;

  static _AxichatDcGetMsgRfc822BodyDart? _loadGetRfc822Body() {
    try {
      final library = loadDeltaLibrary();
      final symbol =
          library.lookup<ffi.NativeFunction<_AxichatDcGetMsgRfc822BodyNative>>(
        'axichat_dc_get_msg_rfc822_body',
      );
      return symbol.asFunction<_AxichatDcGetMsgRfc822BodyDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  DeltaMessageRfc822Body? read(
    ffi.Pointer<dc_context_t> context,
    int messageId,
    DeltaChatBindings bindings,
  ) {
    final fn = _getRfc822Body;
    if (fn == null || messageId <= _zeroValue) {
      return null;
    }
    final raw = _cleanString(
      _takeString(fn(context, messageId), bindings: bindings),
    );
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return null;
    }
    return DeltaMessageRfc822Body.fromJson(Map<String, Object?>.from(decoded));
  }
}

final _DeltaOptionalMsgRfc822Body _deltaOptionalMsgRfc822Body =
    _DeltaOptionalMsgRfc822Body();

final class _DeltaOptionalChatContactId {
  _DeltaOptionalChatContactId() : _getContactId = _loadGetContactId();

  final _DcChatGetContactIdDart? _getContactId;

  static _DcChatGetContactIdDart? _loadGetContactId() {
    try {
      final library = loadDeltaLibrary();
      final symbol =
          library.lookup<ffi.NativeFunction<_DcChatGetContactIdNative>>(
        'dc_chat_get_contact_id',
      );
      return symbol.asFunction<_DcChatGetContactIdDart>();
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) {
        rethrow;
      }
      return null;
    }
  }

  int? read(ffi.Pointer<dc_chat_t> chat) {
    final fn = _getContactId;
    if (fn == null) return null;
    final contactId = fn(chat);
    return contactId == _zeroValue ? null : contactId;
  }
}

final _DeltaOptionalChatContactId _deltaOptionalChatContactId =
    _DeltaOptionalChatContactId();

final class _DeltaOptionalChatSendCapabilities {
  _DeltaOptionalChatSendCapabilities()
      : _canSend = _loadChatBool('dc_chat_can_send'),
        _isEncrypted = _loadChatBool('dc_chat_is_encrypted');

  final _DcChatBoolDart? _canSend;
  final _DcChatBoolDart? _isEncrypted;

  static _DcChatBoolDart? _loadChatBool(String symbolName) {
    final library = loadDeltaLibrary();
    if (!library.providesSymbol(symbolName)) {
      return null;
    }
    return library
        .lookup<ffi.NativeFunction<_DcChatBoolNative>>(symbolName)
        .asFunction<_DcChatBoolDart>();
  }

  DeltaChatSendCapabilities read(ffi.Pointer<dc_chat_t> chat) {
    final canSend = _canSend?.call(chat);
    final isEncrypted = _isEncrypted?.call(chat);
    return DeltaChatSendCapabilities(
      exists: true,
      canSend: canSend == null ? null : canSend != _zeroValue,
      isEncrypted: isEncrypted == null ? null : isEncrypted != _zeroValue,
    );
  }
}

final _DeltaOptionalChatSendCapabilities _deltaOptionalChatSendCapabilities =
    _DeltaOptionalChatSendCapabilities();

final class _DeltaOptionalMessageInfoType {
  _DeltaOptionalMessageInfoType() : _getInfoType = _loadGetInfoType();

  final _DcMsgGetInfoTypeDart? _getInfoType;

  static _DcMsgGetInfoTypeDart? _loadGetInfoType() {
    final library = loadDeltaLibrary();
    const symbolName = 'dc_msg_get_info_type';
    if (!library.providesSymbol(symbolName)) {
      return null;
    }
    return library
        .lookup<ffi.NativeFunction<_DcMsgGetInfoTypeNative>>(symbolName)
        .asFunction<_DcMsgGetInfoTypeDart>();
  }

  int? read(ffi.Pointer<dc_msg_t> message) {
    final fn = _getInfoType;
    if (fn == null) return null;
    final infoType = fn(message);
    return infoType == DeltaMessageInfo.unknown ? null : infoType;
  }
}

final _DeltaOptionalMessageInfoType _deltaOptionalMessageInfoType =
    _DeltaOptionalMessageInfoType();

final class _DeltaOptionalOauth2Url {
  _DeltaOptionalOauth2Url() : _getOauth2Url = _loadOauth2Url();

  final _DcGetOauth2UrlDart? _getOauth2Url;

  static _DcGetOauth2UrlDart? _loadOauth2Url() {
    try {
      final library = loadDeltaLibrary();
      final symbol = library.lookup<ffi.NativeFunction<_DcGetOauth2UrlNative>>(
        'dc_get_oauth2_url',
      );
      return symbol.asFunction<_DcGetOauth2UrlDart>();
    } on Exception {
      return null;
    }
  }

  String? read(
    ffi.Pointer<dc_context_t> context,
    String address,
    String redirectUri,
    DeltaChatBindings bindings,
  ) {
    final fn = _getOauth2Url;
    if (fn == null) return null;
    final ptr = _withCString(address, (addrPtr) {
      return _withCString(redirectUri, (redirectPtr) {
        return fn(context, addrPtr, redirectPtr);
      });
    });
    return _takeString(ptr, bindings: bindings);
  }
}

final _DeltaOptionalOauth2Url _deltaOptionalOauth2Url =
    _DeltaOptionalOauth2Url();

class DeltaMessageType {
  static const int undefined = DC_MSG_UNDEFINED;
  static const int text = DC_MSG_TEXT;
  static const int image = DC_MSG_IMAGE;
  static const int gif = DC_MSG_GIF;
  static const int sticker = DC_MSG_STICKER;
  static const int audio = DC_MSG_AUDIO;
  static const int voice = DC_MSG_VOICE;
  static const int video = DC_MSG_VIDEO;
  static const int file = DC_MSG_FILE;
  static const int call = DC_MSG_CALL;
  static const int webxdc = DC_MSG_WEBXDC;
  static const int vcard = DC_MSG_VCARD;
}

class DeltaMessageInfo {
  static const int unknown = DC_INFO_UNKNOWN;
  static const int groupNameChanged = DC_INFO_GROUP_NAME_CHANGED;
  static const int groupImageChanged = DC_INFO_GROUP_IMAGE_CHANGED;
  static const int memberAddedToGroup = DC_INFO_MEMBER_ADDED_TO_GROUP;
  static const int memberRemovedFromGroup = DC_INFO_MEMBER_REMOVED_FROM_GROUP;
  static const int autocryptSetupMessage = DC_INFO_AUTOCRYPT_SETUP_MESSAGE;
  static const int secureJoinMessage = DC_INFO_SECURE_JOIN_MESSAGE;
  static const int locationStreamingEnabled = DC_INFO_LOCATIONSTREAMING_ENABLED;
  static const int locationOnly = DC_INFO_LOCATION_ONLY;
  static const int ephemeralTimerChanged = DC_INFO_EPHEMERAL_TIMER_CHANGED;
  static const int protectionEnabled = DC_INFO_PROTECTION_ENABLED;
  static const int invalidUnencryptedMail = DC_INFO_INVALID_UNENCRYPTED_MAIL;
  static const int webxdcInfoMessage = DC_INFO_WEBXDC_INFO_MESSAGE;
  static const int chatE2ee = DC_INFO_CHAT_E2EE;
}

class DeltaMessageState {
  static const int undefined = DC_STATE_UNDEFINED;
  static const int inFresh = DC_STATE_IN_FRESH;
  static const int inNoticed = DC_STATE_IN_NOTICED;
  static const int inSeen = DC_STATE_IN_SEEN;
  static const int outPreparing = DC_STATE_OUT_PREPARING;
  static const int outDraft = DC_STATE_OUT_DRAFT;
  static const int outPending = DC_STATE_OUT_PENDING;
  static const int outFailed = DC_STATE_OUT_FAILED;
  static const int outDelivered = DC_STATE_OUT_DELIVERED;
  static const int outMdnRcvd = DC_STATE_OUT_MDN_RCVD;
}

class DeltaMessageId {
  static const int none = DC_MSG_NO_ID;
  static const int marker1 = DC_MSG_ID_MARKER1;
  static const int dayMarker = DC_MSG_ID_DAYMARKER;
}

enum DeltaOpenPgpKeyKind {
  public(1),
  private(2);

  const DeltaOpenPgpKeyKind(this.nativeValue);

  final int nativeValue;
}

final class DeltaOpenPgpKeyMetadata {
  const DeltaOpenPgpKeyMetadata({
    required this.kind,
    required this.fingerprint,
    required this.userIds,
    required this.hasExpectedAddress,
    required this.hasEncryptionCapability,
    this.isProtected = false,
  });

  factory DeltaOpenPgpKeyMetadata.fromJson(Map<String, Object?> json) {
    final kindValue = json['kind']?.toString();
    return DeltaOpenPgpKeyMetadata(
      kind: switch (kindValue) {
        'public' => DeltaOpenPgpKeyKind.public,
        'private' => DeltaOpenPgpKeyKind.private,
        _ => throw DeltaOperationException(
          'Invalid OpenPGP key metadata kind: $kindValue',
        ),
      },
      fingerprint: json['fingerprint']?.toString() ?? '',
      userIds: switch (json['userIds']) {
        final List<Object?> values =>
          values
              .map((value) => value?.toString() ?? '')
              .where((value) => value.trim().isNotEmpty)
              .toList(growable: false),
        _ => const <String>[],
      },
      hasExpectedAddress: json['hasExpectedAddress'] == true,
      isProtected: json['protected'] == true,
      hasEncryptionCapability: json['hasEncryptionCapability'] == true,
    );
  }

  final DeltaOpenPgpKeyKind kind;
  final String fingerprint;
  final List<String> userIds;
  final bool hasExpectedAddress;
  final bool hasEncryptionCapability;
  final bool isProtected;
}

final class DeltaContactPublicKeyImport {
  const DeltaContactPublicKeyImport({
    required this.metadata,
    required this.contactId,
    required this.chatId,
  });

  factory DeltaContactPublicKeyImport.fromJson(Map<String, Object?> json) {
    return DeltaContactPublicKeyImport(
      metadata: DeltaOpenPgpKeyMetadata.fromJson(json),
      contactId: _jsonInt(json['contactId']),
      chatId: _jsonInt(json['chatId']),
    );
  }

  final DeltaOpenPgpKeyMetadata metadata;
  final int contactId;
  final int chatId;
}

final class DeltaContactPublicKeyRemoval {
  const DeltaContactPublicKeyRemoval({
    required this.contactId,
    required this.chatId,
    required this.fallbackContactId,
    required this.fingerprint,
  });

  factory DeltaContactPublicKeyRemoval.fromJson(Map<String, Object?> json) {
    return DeltaContactPublicKeyRemoval(
      contactId: _jsonInt(json['contactId']),
      chatId: _jsonInt(json['chatId']),
      fallbackContactId: _jsonInt(json['fallbackContactId']),
      fingerprint: json['fingerprint']?.toString() ?? '',
    );
  }

  final int contactId;
  final int chatId;
  final int fallbackContactId;
  final String fingerprint;
}

class DeltaVideoChatType {
  static const int unknown = DC_VIDEOCHATTYPE_UNKNOWN;
  static const int basicWebrtc = DC_VIDEOCHATTYPE_BASICWEBRTC;
}

class DeltaDownloadState {
  static const int done = DC_DOWNLOAD_DONE;
  static const int available = DC_DOWNLOAD_AVAILABLE;
  static const int failure = DC_DOWNLOAD_FAILURE;
  static const int undecipherable = DC_DOWNLOAD_UNDECIPHERABLE;
  static const int inProgress = DC_DOWNLOAD_IN_PROGRESS;

  static bool isIncomplete(int? state) =>
      state == available || state == failure || state == inProgress;
}

class DeltaChatType {
  static const int undefined = DC_CHAT_TYPE_UNDEFINED;
  static const int single = DC_CHAT_TYPE_SINGLE;
  static const int group = DC_CHAT_TYPE_GROUP;
  static const int mailingList = DC_CHAT_TYPE_MAILINGLIST;
  static const int outBroadcast = DC_CHAT_TYPE_OUT_BROADCAST;
  static const int inBroadcast = DC_CHAT_TYPE_IN_BROADCAST;
}

class DeltaChatId {
  static const int none = DC_CHAT_NO_CHAT;
  static const int archivedLink = DC_CHAT_ID_ARCHIVED_LINK;
  static const int allDoneHint = DC_CHAT_ID_ALLDONE_HINT;
  static const int lastSpecial = DC_CHAT_ID_LAST_SPECIAL;
}

class DeltaChatVisibility {
  static const int normal = DC_CHAT_VISIBILITY_NORMAL;
  static const int archived = DC_CHAT_VISIBILITY_ARCHIVED;
  static const int pinned = DC_CHAT_VISIBILITY_PINNED;
}

class DeltaContactId {
  static const int self = DC_CONTACT_ID_SELF;
  static const int info = DC_CONTACT_ID_INFO;
  static const int device = DC_CONTACT_ID_DEVICE;
  static const int lastSpecial = DC_CONTACT_ID_LAST_SPECIAL;
}

class DeltaImexMode {
  static const int exportSelfKeys = DC_IMEX_EXPORT_SELF_KEYS;
  static const int importSelfKeys = DC_IMEX_IMPORT_SELF_KEYS;
  static const int exportBackup = DC_IMEX_EXPORT_BACKUP;
  static const int importBackup = DC_IMEX_IMPORT_BACKUP;
}

class DeltaChatMessageFlags {
  static const int addDayMarker = DC_GCM_ADDDAYMARKER;
}

class DeltaQrCodeType {
  static const int askVerifyContact = DC_QR_ASK_VERIFYCONTACT;
  static const int askVerifyGroup = DC_QR_ASK_VERIFYGROUP;
  static const int askJoinBroadcast = DC_QR_ASK_JOIN_BROADCAST;
  static const int fingerprintOk = DC_QR_FPR_OK;
  static const int fingerprintMismatch = DC_QR_FPR_MISMATCH;
  static const int fingerprintWithoutAddr = DC_QR_FPR_WITHOUT_ADDR;
  static const int account = DC_QR_ACCOUNT;
  static const int backup2 = DC_QR_BACKUP2;
  static const int backupTooNew = DC_QR_BACKUP_TOO_NEW;
  static const int webRtc = DC_QR_WEBRTC;
  static const int proxy = DC_QR_PROXY;
  static const int address = DC_QR_ADDR;
  static const int text = DC_QR_TEXT;
  static const int url = DC_QR_URL;
  static const int error = DC_QR_ERROR;
  static const int withdrawVerifyContact = DC_QR_WITHDRAW_VERIFYCONTACT;
  static const int withdrawVerifyGroup = DC_QR_WITHDRAW_VERIFYGROUP;
  static const int withdrawJoinBroadcast = DC_QR_WITHDRAW_JOINBROADCAST;
  static const int reviveVerifyContact = DC_QR_REVIVE_VERIFYCONTACT;
  static const int reviveVerifyGroup = DC_QR_REVIVE_VERIFYGROUP;
  static const int reviveJoinBroadcast = DC_QR_REVIVE_JOINBROADCAST;
  static const int login = DC_QR_LOGIN;
}

class DeltaSocketMode {
  static const int auto = DC_SOCKET_AUTO;
  static const int ssl = DC_SOCKET_SSL;
  static const int starttls = DC_SOCKET_STARTTLS;
  static const int plain = DC_SOCKET_PLAIN;
}

class DeltaShowEmails {
  static const int off = DC_SHOW_EMAILS_OFF;
  static const int acceptedContacts = DC_SHOW_EMAILS_ACCEPTED_CONTACTS;
  static const int all = DC_SHOW_EMAILS_ALL;
}

class DeltaMediaQuality {
  static const int balanced = DC_MEDIA_QUALITY_BALANCED;
  static const int worse = DC_MEDIA_QUALITY_WORSE;
}

class DeltaEventCode {
  static const int imapInboxIdle = 106;
  static const int authenticationCompleted = 2601;
  static const int info = DC_EVENT_INFO;
  static const int warning = DC_EVENT_WARNING;
  static const int error = DC_EVENT_ERROR;
  static const int errorSelfNotInGroup = DC_EVENT_ERROR_SELF_NOT_IN_GROUP;
  static const int msgsChanged = DC_EVENT_MSGS_CHANGED;
  static const int reactionsChanged = DC_EVENT_REACTIONS_CHANGED;
  static const int incomingReaction = DC_EVENT_INCOMING_REACTION;
  static const int incomingWebxdcNotify = DC_EVENT_INCOMING_WEBXDC_NOTIFY;
  static const int msgsNoticed = DC_EVENT_MSGS_NOTICED;
  static const int incomingMsg = DC_EVENT_INCOMING_MSG;
  static const int incomingMsgBunch = DC_EVENT_INCOMING_MSG_BUNCH;
  static const int msgDelivered = DC_EVENT_MSG_DELIVERED;
  static const int msgFailed = DC_EVENT_MSG_FAILED;
  static const int msgRead = DC_EVENT_MSG_READ;
  static const int msgDeleted = 2016;
  static const int chatModified = DC_EVENT_CHAT_MODIFIED;
  static const int chatEphemeralTimerModified =
      DC_EVENT_CHAT_EPHEMERAL_TIMER_MODIFIED;
  static const int chatDeleted = DC_EVENT_CHAT_DELETED;
  static const int contactsChanged = DC_EVENT_CONTACTS_CHANGED;
  static const int locationChanged = DC_EVENT_LOCATION_CHANGED;
  static const int configureProgress = DC_EVENT_CONFIGURE_PROGRESS;
  static const int imexProgress = DC_EVENT_IMEX_PROGRESS;
  static const int imexFileWritten = DC_EVENT_IMEX_FILE_WRITTEN;
  static const int securejoinInviterProgress =
      DC_EVENT_SECUREJOIN_INVITER_PROGRESS;
  static const int securejoinJoinerProgress =
      DC_EVENT_SECUREJOIN_JOINER_PROGRESS;
  static const int connectivityChanged = DC_EVENT_CONNECTIVITY_CHANGED;
  static const int selfavatarChanged = DC_EVENT_SELFAVATAR_CHANGED;
  static const int webxdcStatusUpdate = DC_EVENT_WEBXDC_STATUS_UPDATE;
  static const int webxdcInstanceDeleted = DC_EVENT_WEBXDC_INSTANCE_DELETED;
  static const int webxdcRealtimeData = DC_EVENT_WEBXDC_REALTIME_DATA;
  static const int accountsBackgroundFetchDone =
      DC_EVENT_ACCOUNTS_BACKGROUND_FETCH_DONE;
  static const int channelOverflow = DC_EVENT_CHANNEL_OVERFLOW;
  static const int incomingCall = DC_EVENT_INCOMING_CALL;
  static const int incomingCallAccepted = DC_EVENT_INCOMING_CALL_ACCEPTED;
  static const int outgoingCallAccepted = DC_EVENT_OUTGOING_CALL_ACCEPTED;
  static const int callEnded = DC_EVENT_CALL_ENDED;
}

class DeltaContactListFlags {
  static const int verifiedOnly = DC_GCL_VERIFIED_ONLY;
  static const int addSelf = DC_GCL_ADD_SELF;
  static const int address = DC_GCL_ADDRESS;
}

class DeltaChatlistFlags {
  static const int archivedOnly = DC_GCL_ARCHIVED_ONLY;
  static const int noSpecials = DC_GCL_NO_SPECIALS;
  static const int addAllDoneHint = DC_GCL_ADD_ALLDONE_HINT;
  static const int forForwarding = DC_GCL_FOR_FORWARDING;
}

class DeltaChatlistEntry {
  const DeltaChatlistEntry({required this.chatId, required this.msgId});

  final int chatId;
  final int msgId;
}

const int _deltaMessageIdInitial = DeltaMessageId.none;
const int _freshMessageCountDefault = 0;

class DeltaFreshMessageCount {
  const DeltaFreshMessageCount({required this.count, required this.supported});

  const DeltaFreshMessageCount.unsupported()
      : count = _freshMessageCountDefault,
        supported = false;

  final int count;
  final bool supported;
}

class DeltaContextHandle implements ffi.Finalizable {
  DeltaContextHandle._owned(
    this._bindings,
    this._context, {
    required this._finalizer,
    required DeltaContextBackgroundFetchRunner this._contextBackgroundFetchRunner,
    required this._onShutdownProgress,
  })  : _accountsOwner = null,
        _accountId = null {
    _finalizer?.attach(this, _context.cast(), detach: this);
  }

  DeltaContextHandle._accountReference(
    this._bindings,
    this._context,
    this._accountsOwner,
    this._accountId,
    this._contextBackgroundFetchRunner,
    this._onShutdownProgress,
    this._finalizer,
  ) {
    _finalizer?.attach(this, _context.cast(), detach: this);
  }

  final DeltaChatBindings _bindings;
  final ffi.Pointer<dc_context_t> _context;

  int get authenticationSession {
    _ensureState(_opened && !_closed, 'read authentication session');
    final read = loadDeltaLibrary().lookupFunction<
        ffi.Uint64 Function(ffi.Pointer<dc_context_t>),
        int Function(
            ffi.Pointer<dc_context_t>)>('axichat_dc_authentication_session');
    return read(_context);
  }

  final ffi.NativeFinalizer? _finalizer;
  final DeltaAccountsHandle? _accountsOwner;
  final int? _accountId;
  final DeltaContextBackgroundFetchRunner? _contextBackgroundFetchRunner;
  final void Function(String)? _onShutdownProgress;
  static const _lastSpecialContactId = DeltaContactId.lastSpecial;

  int? get accountId => _accountId;

  int get nativeContextId {
    _ensureState(_opened && !_closed, 'read context ID');
    final id = _bindings.dc_get_id(_context).toUnsigned(32);
    if (id == 0 || (_accountsOwner != null && id != _accountId)) {
      throw const DeltaStateException('Invalid native context ID');
    }
    return id;
  }

  String get blobDirectoryPath {
    _ensureState(_opened && !_closed, 'read the blob directory');
    final path = _takeString(
      _bindings.dc_get_blobdir(_context),
      bindings: _bindings,
    );
    if (path == null || path.isEmpty) {
      throw const DeltaOperationException(
          'Delta blob directory is unavailable');
    }
    return path;
  }

  bool get supportsMessageInfo => _deltaOptionalMsgInfo.isAvailable;

  bool get supportsMessageRfc724Mid => _deltaOptionalMsgRfc724Mid.isAvailable;

  bool get supportsMessageDebugInfo => _deltaOptionalMsgDebugInfo.isAvailable;

  bool get supportsMessageRfc822Body => _deltaOptionalMsgRfc822Body.isAvailable;

  _DeltaEventLoop? _eventLoop;
  Future<void>? _idleEventLoopDisposal;
  Future<bool>? _activeBackgroundFetch;
  Future<void> _ioOperations = Future<void>.value();
  Future<void>? _activeConfiguration;
  Future<void>? _activeOpen;
  Future<void>? _closeFuture;

  bool _opened = false;
  bool _closed = false;
  bool _ioRunning = false;
  bool? _supportsMessageIsOutgoing;
  bool? _supportsFreshMsgs;
  bool? _supportsFreshMsgCount;
  bool? _supportsMarkNoticed;
  bool? _supportsMarkSeen;
  bool? _supportsQuote;
  bool? _supportsForward;
  bool? _supportsDraft;
  bool? _supportsSearch;
  bool? _supportsVisibility;
  bool? _supportsDownload;
  bool? _supportsResend;
  bool? _supportsContactList;
  bool? _supportsMessageGetHtml;
  bool? _supportsMessageSetHtml;
  bool? _supportsMessageShowPadlock;

  Future<void> open({required String passphrase}) async {
    _ensureState(!_closed, 'open a closed context');
    if (_opened) return;
    if (_accountsOwner != null && _finalizer != null) {
      final pending = _activeOpen;
      if (pending != null) return pending;
      final opening = _openAccount(passphrase);
      _activeOpen = opening;
      try {
        await opening;
      } finally {
        _activeOpen = null;
      }
      return;
    }
    final result = _withCString(passphrase, (passPtr) {
      return _bindings.dc_context_open(_context, passPtr);
    });
    if (result == 0) {
      final isOpen = _maybeIsOpen();
      if (isOpen != true) {
        throw const DeltaOperationException('Failed to open context');
      }
    }
    _opened = true;
  }

  Future<void> _openAccount(String passphrase) async {
    final prepare = loadDeltaLibrary().lookupFunction<
        ffi.Uint64 Function(ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>),
        int Function(ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>)>(
      'axichat_dc_prepare_context_open',
    );
    final id = _withCString(passphrase, (value) => prepare(_context, value));
    final result = await _finishNativeOperation(id);
    if (_closed || _accountsOwner!._disposed) {
      throw const DeltaOperationException('Account closed during open');
    }
    if (result != '1' && (result != '0' || _maybeIsOpen() != true)) {
      throw const DeltaOperationException('Failed to open context');
    }
    _opened = true;
  }

  bool get isConfigured {
    _ensureState(_opened, 'check configuration state');
    return _bindings.dc_is_configured(_context) != 0;
  }

  Future<void> configureAccount({
    required String address,
    required String password,
    Map<String, String> additional = const {},
  }) async {
    _ensureState(_opened && !_closed, 'configure account');
    if (_activeConfiguration != null) {
      throw const DeltaOperationException('Configuration is already running');
    }
    final operation = _configureAccount(address, password, additional);
    _activeConfiguration = operation;
    try {
      await operation;
    } finally {
      if (identical(_activeConfiguration, operation)) {
        _activeConfiguration = null;
      }
    }
  }

  Future<void> _configureAccount(
      String address, String password, Map<String, String> additional) async {
    final session = authenticationSession;
    final contextAddress = _context.address;
    await _setConfig('addr', address);
    await _setConfig('mail_pw', password);

    for (final entry in additional.entries) {
      await _setConfig(entry.key, entry.value);
    }

    await _runNativeConfiguration(contextAddress,
        session: session, account: address);
  }

  Future<void> setConfig({required String key, required String value}) async {
    _ensureState(_opened, 'set config $key');
    await _setConfig(key, value);
  }

  Future<bool> setConfigIfSupported({
    required String key,
    required String value,
  }) async {
    _ensureState(_opened, 'set config $key');
    final result = _withCString(key, (keyPtr) {
      return _withCString(value, (valuePtr) {
        return _bindings.dc_set_config(_context, keyPtr, valuePtr);
      });
    });
    if (result != _zeroValue) {
      return true;
    }
    final details = _lastError();
    if (details == _deltaUnsupportedConfigKeyMessage) {
      return false;
    }
    final suffix = details == null || details.isEmpty ? '' : ': $details';
    throw DeltaOperationException('Failed to set config $key$suffix');
  }

  Future<String?> getConfig(String key) async {
    _ensureState(_opened, 'get config $key');
    return _deltaOptionalConfig.read(_context, key, _bindings);
  }

  Future<String?> getOauth2Url({
    required String address,
    required String redirectUri,
  }) async {
    _ensureState(_opened, 'get oauth2 url');
    return _deltaOptionalOauth2Url.read(
      _context,
      address,
      redirectUri,
      _bindings,
    );
  }

  Future<void> startIo() async {
    _ensureState(_opened && !_closed, 'start IO');
    final owner = _accountsOwner;
    if (owner != null) {
      await owner.startIo();
      return;
    }
    await _setIoRunning(true);
  }

  Future<void> stopIo() async {
    final owner = _accountsOwner;
    if (owner != null) {
      await owner.stopIo();
      return;
    }
    final activeFetch = _activeBackgroundFetch;
    try {
      await _signalActiveBackgroundFetch(activeFetch);
    } finally {
      try {
        await _setIoRunning(false);
      } finally {
        await _awaitActiveBackgroundFetch(activeFetch);
      }
    }
  }

  Future<void> _setIoRunning(bool start) {
    final previous = _ioOperations;
    final operation = () async {
      await previous;
      if (_ioRunning == start) return;
      await _runNativeIo(_context.address, accounts: false, start: start);
      _ioRunning = start;
    }();
    _ioOperations = operation.then<void>((_) {},
        onError: (Object error, StackTrace stackTrace) {});
    return operation;
  }

  Future<void> maybeNetworkAvailable() async {
    _ensureState(_opened, 'notify network availability');
    _bindings.dc_maybe_network(_context);
  }

  Future<void> maybeNetworkLost() async {
    _ensureState(_opened, 'notify network change');
    _bindings.dc_maybe_network(_context);
  }

  Future<bool> backgroundFetch(Duration timeout) async {
    if (_closed) return false;
    _ensureState(_opened, 'background fetch');
    final active = _activeBackgroundFetch;
    if (active != null) {
      return active;
    }
    final timeoutSeconds = timeout.inSeconds;
    final runner = _contextBackgroundFetchRunner;
    if (timeoutSeconds <= 2 || runner == null) {
      return false;
    }
    final task = Future<bool>.sync(
      () => runner(
        contextAddress: _context.address,
        timeoutSeconds: timeoutSeconds,
      ),
    );
    _activeBackgroundFetch = task;
    try {
      return await task;
    } finally {
      if (identical(_activeBackgroundFetch, task)) {
        _activeBackgroundFetch = null;
      }
    }
  }

  Future<void> cancelBackgroundFetch() async {
    final activeFetch = _activeBackgroundFetch;
    await _signalActiveBackgroundFetch(activeFetch);
  }

  Stream<DeltaCoreEvent> events() {
    final owner = _accountsOwner;
    final accountId = _accountId;
    if (owner != null && accountId != null) {
      return owner.eventsFor(accountId);
    }
    if (_closed) {
      return const Stream<DeltaCoreEvent>.empty();
    }
    _eventLoop ??= _DeltaEventLoop(
      emitterFactory: () => _bindings.dc_get_event_emitter(_context),
      debugLabel: 'context-${_context.address}',
      onIdle: _disposeIdleEventLoop,
    );
    return _eventLoop!.stream;
  }

  Future<int> createContact({
    required String address,
    required String displayName,
  }) async {
    final contactId = _withCString(displayName, (namePtr) {
      return _withCString(address, (addrPtr) {
        return _bindings.dc_create_contact(_context, namePtr, addrPtr);
      });
    });
    _ensurePositive(contactId, 'create contact', _lastError);
    return contactId;
  }

  Future<int> createChatByContactId(int contactId) async {
    final chatId = _bindings.dc_create_chat_by_contact_id(_context, contactId);
    _ensurePositive(chatId, 'create chat from contact', _lastError);
    return chatId;
  }

  Future<String> exportPrivateKey({
    required String address,
    required String passphrase,
    required bool create,
  }) async {
    final result = await _selfKey(address, passphrase, create: create);
    if (result['armored'] case final String armored) return armored;
    throw const DeltaOperationException('Missing protected key');
  }

  Future<bool> importPrivateKey({
    required String address,
    required String passphrase,
    required String armored,
    required String fingerprint,
  }) async {
    final result = await _selfKey(
      address,
      passphrase,
      armored: armored,
      fingerprint: fingerprint,
    );
    return result['ok'] == true;
  }

  Future<Map<String, Object?>> _selfKey(
    String address,
    String passphrase, {
    String? armored,
    String? fingerprint,
    bool create = false,
  }) async {
    _ensureState(_opened && !_closed, 'access private key');
    final prepare = loadDeltaLibrary()
        .lookupFunction<
          ffi.Uint64 Function(
            ffi.Pointer<dc_context_t>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            ffi.Int32,
          ),
          int Function(
            ffi.Pointer<dc_context_t>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            ffi.Pointer<ffi.Char>,
            int,
          )
        >('axichat_dc_prepare_self_key');
    final id = _withSecret(
      address,
      (owner) => _withSecret(
        passphrase,
        (password) => _withSecret(
          armored,
          (key) => _withSecret(
            fingerprint,
            (fp) => prepare(_context, owner, password, key, fp, create ? 1 : 0),
          ),
        ),
      ),
    );
    final result = await _finishNativeOperation(id);
    if (_closed || _accountsOwner?._disposed == true) {
      throw const DeltaOperationException(
        'Account closed during key operation',
      );
    }
    return _parseAxichatJsonResult(
      result,
      operation: 'process private key',
      allowUnlockFailure: armored != null,
    );
  }

  Future<DeltaOpenPgpKeyMetadata> inspectOpenPgpKey({
    required String armored,
    required String expectedAddress,
    required DeltaOpenPgpKeyKind expectedKind,
  }) async {
    _ensureState(_opened, 'inspect OpenPGP key');
    final json = _withSecret(armored, (keyPtr) {
      return _withCString(expectedAddress, (addrPtr) {
        return _takeString(
          _bindings.axichat_dc_inspect_openpgp_key(
            keyPtr,
            addrPtr,
            expectedKind.nativeValue,
          ),
          bindings: _bindings,
        );
      });
    });
    final parsed = _parseAxichatJsonResult(
      json,
      operation: 'inspect OpenPGP key',
    );
    return DeltaOpenPgpKeyMetadata.fromJson(parsed);
  }

  Future<DeltaContactPublicKeyImport> importContactPublicKey({
    required String address,
    required String displayName,
    required String armoredPublicKey,
  }) async {
    _ensureState(_opened, 'import contact OpenPGP key');
    final json = _withCString(address, (addrPtr) {
      return _withCString(displayName, (namePtr) {
        return _withCString(armoredPublicKey, (keyPtr) {
          return _takeString(
            _bindings.axichat_dc_import_contact_public_key(
              _context,
              addrPtr,
              namePtr,
              keyPtr,
            ),
            bindings: _bindings,
          );
        });
      });
    });
    final parsed = _parseAxichatJsonResult(
      json,
      operation: 'import contact OpenPGP key',
    );
    return DeltaContactPublicKeyImport.fromJson(parsed);
  }

  Future<DeltaContactPublicKeyRemoval> removeContactPublicKey({
    required String address,
    required String fingerprint,
    required int contactId,
    required int chatId,
  }) async {
    _ensureState(_opened, 'remove contact OpenPGP key');
    final json = _withCString(address, (addrPtr) {
      return _withCString(fingerprint, (fingerprintPtr) {
        return _takeString(
          _bindings.axichat_dc_remove_contact_public_key(
            _context,
            addrPtr,
            fingerprintPtr,
            contactId,
            chatId,
          ),
          bindings: _bindings,
        );
      });
    });
    final parsed = _parseAxichatJsonResult(
      json,
      operation: 'remove contact OpenPGP key',
    );
    return DeltaContactPublicKeyRemoval.fromJson(parsed);
  }

  Future<int?> lookupContactIdByAddress(String address) async {
    _ensureState(_opened, 'lookup contact');
    final contactId = _withCString(address, (addrPtr) {
      return _bindings.dc_lookup_contact_id_by_addr(_context, addrPtr);
    });
    return contactId == 0 ? null : contactId;
  }

  Map<int, bool> addressBlockStates(String address) {
    _ensureState(_opened, 'get address block states');
    final getStates = loadDeltaLibrary().lookupFunction<
        ffi.Pointer<ffi.Char> Function(
            ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>),
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>,
            ffi.Pointer<ffi.Char>)>('axichat_dc_get_address_block_states');
    final raw = _withCString(
        address,
        (pointer) =>
            _takeString(getStates(_context, pointer), bindings: _bindings));
    if (raw == null) {
      throw DeltaOperationException('Failed to read address block states');
    }
    final rows = jsonDecode(raw) as List;
    return {for (final row in rows.cast<List>()) row[0] as int: row[1] as bool};
  }

  Future<void> blockContact(int contactId) async {
    _setContactBlocked(contactId, blocked: true);
  }

  Future<void> unblockContact(int contactId) async {
    _setContactBlocked(contactId, blocked: false);
  }

  void _setContactBlocked(int contactId, {required bool blocked}) {
    final operation = blocked ? 'block contact' : 'unblock contact';
    _ensureState(_opened, operation);
    try {
      _bindings.dc_block_contact(_context, contactId, blocked ? 1 : 0);
    } on ArgumentError catch (error) {
      throw DeltaOperationException(
        _nativeContactBlockErrorMessage(
          operation: operation,
          contactId: contactId,
          message: error.message,
        ),
      );
    } on UnsupportedError catch (error) {
      throw DeltaOperationException(
        _nativeContactBlockErrorMessage(
          operation: operation,
          contactId: contactId,
          message: error.message,
        ),
      );
    }
  }

  Future<DeltaContact?> getContact(int contactId) async {
    _ensureState(_opened, 'get contact');
    final contactPtr = _bindings.dc_get_contact(_context, contactId);
    if (contactPtr == ffi.nullptr) {
      return null;
    }
    try {
      final address = _cleanString(
        _takeString(
          _bindings.dc_contact_get_addr(contactPtr),
          bindings: _bindings,
        ),
      );
      final name = _cleanString(
        _takeString(
          _bindings.dc_contact_get_name(contactPtr),
          bindings: _bindings,
        ),
      );
      return DeltaContact(id: contactId, address: address, name: name);
    } finally {
      _bindings.dc_contact_unref(contactPtr);
    }
  }

  Future<int> sendText({
    required int chatId,
    required String message,
    String? subject,
    String? html,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
    Future<void> Function()? beforeSubmit,
  }) async {
    _ensureState(_opened, _deltaSendTextOperation);
    final deltaMessage = _bindings.dc_msg_new(_context, DeltaMessageType.text);
    if (deltaMessage == ffi.nullptr) {
      throw const DeltaAllocationException(_deltaMessageAllocationError);
    }
    try {
      _withCString(message, (msgPtr) {
        _bindings.dc_msg_set_text(deltaMessage, msgPtr);
      });
      final normalizedHtml = html?.trim();
      if (normalizedHtml != null && normalizedHtml.isNotEmpty) {
        _setMessageHtml(deltaMessage, normalizedHtml);
      }
      final normalizedSubject = subject?.trim();
      if (normalizedSubject != null && normalizedSubject.isNotEmpty) {
        _withCString(normalizedSubject, (subjectPtr) {
          _bindings.dc_msg_set_subject(deltaMessage, subjectPtr);
        });
      }
      _setOutgoingThread(
          deltaMessage, replyToRfc724Mid, allowAutomaticThreading);
      _applySendOptions(
        deltaMessage,
        operation: _deltaSendTextOperation,
        forcePlaintext: forcePlaintext,
        skipAutocrypt: skipAutocrypt,
      );
      if (beforeSubmit != null) {
        await beforeSubmit();
        _ensureState(_opened, _deltaSendTextOperation);
      }
      final msgId = _bindings.dc_send_msg(_context, chatId, deltaMessage);
      _ensurePositive(msgId, _deltaSendTextOperation, _lastError);
      return msgId;
    } finally {
      _bindings.dc_msg_unref(deltaMessage);
    }
  }

  Future<int> sendFileMessage({
    required int chatId,
    required int viewType,
    required String filePath,
    String? fileName,
    String? mimeType,
    String? text,
    String? subject,
    String? html,
    int? quotedMessageId,
    String? replyToRfc724Mid,
    bool allowAutomaticThreading = true,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
    Future<void> Function()? beforeSubmit,
  }) async {
    _ensureState(_opened, _deltaSendAttachmentOperation);
    if (quotedMessageId != null && replyToRfc724Mid != null) {
      throw ArgumentError(
        'A Delta message can reply through either a local message ID or an '
        'RFC Message-ID, never both.',
      );
    }
    final message = _bindings.dc_msg_new(_context, viewType);
    if (message == ffi.nullptr) {
      throw const DeltaAllocationException(_deltaMessageAllocationError);
    }
    try {
      if (text != null && text.isNotEmpty) {
        _withCString(text, (textPtr) {
          _bindings.dc_msg_set_text(message, textPtr);
        });
      }
      final normalizedHtml = html?.trim();
      if (normalizedHtml != null && normalizedHtml.isNotEmpty) {
        _setMessageHtml(message, normalizedHtml);
      }
      final normalizedSubject = subject?.trim();
      if (normalizedSubject != null && normalizedSubject.isNotEmpty) {
        _withCString(normalizedSubject, (subjectPtr) {
          _bindings.dc_msg_set_subject(message, subjectPtr);
        });
      }
      if (quotedMessageId != null && quotedMessageId > _zeroValue) {
        final quotedMessage = _bindings.dc_get_msg(_context, quotedMessageId);
        if (quotedMessage != ffi.nullptr) {
          try {
            _bindings.dc_msg_set_quote(message, quotedMessage);
          } finally {
            _bindings.dc_msg_unref(quotedMessage);
          }
        }
      }
      if (quotedMessageId == null) {
        _setOutgoingThread(message, replyToRfc724Mid, allowAutomaticThreading);
      }
      _setFileForMessage(
        message,
        filePath: filePath,
        fileName: fileName,
        mimeType: mimeType,
      );
      _applySendOptions(
        message,
        operation: _deltaSendFileOperation,
        forcePlaintext: forcePlaintext,
        skipAutocrypt: skipAutocrypt,
      );
      if (beforeSubmit != null) {
        await beforeSubmit();
        _ensureState(_opened, _deltaSendAttachmentOperation);
      }
      final msgId = _bindings.dc_send_msg(_context, chatId, message);
      _ensurePositive(msgId, _deltaSendFileOperation, _lastError);
      return msgId;
    } finally {
      _bindings.dc_msg_unref(message);
    }
  }

  Future<DeltaChat?> getChat(int chatId) async {
    final chatPtr = _bindings.dc_get_chat(_context, chatId);
    if (chatPtr == ffi.nullptr) {
      return null;
    }
    try {
      final name = _takeString(
        _bindings.dc_chat_get_name(chatPtr),
        bindings: _bindings,
      );
      final type = _bindings.dc_chat_get_type(chatPtr);
      final contactId = _primaryContactIdForChat(chatPtr, chatId, type);
      String? contactAddress;
      String? contactName;
      if (contactId != null) {
        final contactPtr = _bindings.dc_get_contact(_context, contactId);
        if (contactPtr != ffi.nullptr) {
          try {
            contactAddress = _cleanString(
              _takeString(
                _bindings.dc_contact_get_addr(contactPtr),
                bindings: _bindings,
              ),
            );
            contactName = _cleanString(
              _takeString(
                _bindings.dc_contact_get_name(contactPtr),
                bindings: _bindings,
              ),
            );
          } finally {
            _bindings.dc_contact_unref(contactPtr);
          }
        }
      }
      return DeltaChat(
        id: chatId,
        name: name ?? contactName,
        contactAddress: contactAddress,
        contactId: contactId,
        contactName: contactName,
        type: type == 0 ? null : type,
      );
    } finally {
      _bindings.dc_chat_unref(chatPtr);
    }
  }

  Future<DeltaChatSendCapabilities> chatSendCapabilities(int chatId) async {
    _ensureState(_opened, 'get chat send capabilities');
    if (chatId <= _zeroValue) {
      return const DeltaChatSendCapabilities(exists: false);
    }
    final chatPtr = _bindings.dc_get_chat(_context, chatId);
    if (chatPtr == ffi.nullptr) {
      return const DeltaChatSendCapabilities(exists: false);
    }
    try {
      return _deltaOptionalChatSendCapabilities.read(chatPtr);
    } finally {
      _bindings.dc_chat_unref(chatPtr);
    }
  }

  Future<List<DeltaChatlistEntry>> getChatlist({
    int flags = 0,
    String? query,
    int queryId = 0,
  }) async {
    _ensureState(_opened, 'get chat list');
    ffi.Pointer<ffi.Char> queryPointer = ffi.nullptr;
    ffi.Pointer<dc_chatlist_t> chatlistPointer = ffi.nullptr;
    try {
      final normalizedQuery = query?.trim();
      if (normalizedQuery != null && normalizedQuery.isNotEmpty) {
        queryPointer = _toCString(normalizedQuery);
      }
      chatlistPointer = _bindings.dc_get_chatlist(
        _context,
        flags,
        queryPointer,
        queryId,
      );
      if (chatlistPointer == ffi.nullptr) {
        return const <DeltaChatlistEntry>[];
      }
      final count = _bindings.dc_chatlist_get_cnt(chatlistPointer);
      final entries = <DeltaChatlistEntry>[];
      for (var index = 0; index < count; index++) {
        entries.add(
          DeltaChatlistEntry(
            chatId: _bindings.dc_chatlist_get_chat_id(chatlistPointer, index),
            msgId: _bindings.dc_chatlist_get_msg_id(chatlistPointer, index),
          ),
        );
      }
      return entries;
    } catch (error) {
      if (error is ArgumentError || error is UnsupportedError) {
        return const <DeltaChatlistEntry>[];
      }
      rethrow;
    } finally {
      if (chatlistPointer != ffi.nullptr) {
        _bindings.dc_chatlist_unref(chatlistPointer);
      }
      if (queryPointer != ffi.nullptr) {
        malloc.free(queryPointer);
      }
    }
  }

  Future<List<int>> getChatMessageIds({
    required int chatId,
    int flags = 0,
    int beforeMessageId = _deltaMessageIdInitial,
  }) async {
    _ensureState(_opened, 'get chat messages');
    ffi.Pointer<dc_array_t> array = ffi.nullptr;
    try {
      array = _bindings.dc_get_chat_msgs(
        _context,
        chatId,
        flags,
        beforeMessageId,
      );
      if (array == ffi.nullptr) {
        return const <int>[];
      }
      final count = _bindings.dc_array_get_cnt(array);
      final ids = <int>[];
      for (var index = 0; index < count; index++) {
        ids.add(_bindings.dc_array_get_id(array, index));
      }
      return ids;
    } catch (error) {
      if (error is ArgumentError || error is UnsupportedError) {
        return const <int>[];
      }
      rethrow;
    } finally {
      if (array != ffi.nullptr) {
        _bindings.dc_array_unref(array);
      }
    }
  }

  Future<String> fetchMailboxHistory(Map<String, Object?> request) async {
    _ensureState(_opened, 'fetch mailbox history');
    final prepare = loadDeltaLibrary().lookupFunction<
        ffi.Uint64 Function(ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>),
        int Function(ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>)>(
      'axichat_dc_prepare_mailbox_history',
    );
    final id =
        _withCString(jsonEncode(request), (value) => prepare(_context, value));
    final result = await _finishNativeOperation(id);
    if (!result.startsWith('{')) throw DeltaOperationException(result);
    return result;
  }

  Future<String> fetchInboxHistoryPage(int limit) async {
    _ensureState(_opened, 'fetch Inbox history');
    RangeError.checkValueInInterval(limit, 1, 200, 'limit');
    final result = await _runNativeOperation(
        _context.address, _NativeOperation.inboxHistory,
        accounts: false, argument: limit);
    if (!result.startsWith('{')) throw DeltaOperationException(result);
    return result;
  }

  Future<int> maxMessageId() async {
    _ensureState(_opened, 'get max message id');
    return _bindings.axichat_dc_get_max_msg_id(_context);
  }

  Future<List<int>> messageIdsAfter({
    required int afterId,
    required int limit,
  }) async {
    _ensureState(_opened, 'get message ids after cursor');
    if (limit <= _zeroValue) {
      return const <int>[];
    }
    final raw = _cleanString(
      _takeString(
        _bindings.axichat_dc_get_msg_ids_after(_context, afterId, limit),
        bindings: _bindings,
      ),
    );
    if (raw == null || raw.isEmpty) {
      throw DeltaOperationException('Failed to get message ids after cursor');
    }
    final result = _parseAxichatJsonResult(
      raw,
      operation: 'get message ids after cursor',
    );
    final decoded = result['ids'];
    if (decoded is! List) {
      throw DeltaOperationException(
        'Failed to get message ids after cursor: invalid native ids',
      );
    }
    final ids = <int>[];
    for (final value in decoded) {
      if (value is int && value > _zeroValue) {
        ids.add(value);
      }
    }
    return ids;
  }

  int? _primaryContactIdForChat(
    ffi.Pointer<dc_chat_t> chat,
    int chatId,
    int type,
  ) {
    final contactId = _deltaOptionalChatContactId.read(chat);
    if (contactId != null) return contactId;
    final array = _bindings.dc_get_chat_contacts(_context, chatId);
    if (array == ffi.nullptr) {
      return null;
    }
    try {
      final count = _bindings.dc_array_get_cnt(array);
      for (var i = 0; i < count; i++) {
        final id = _bindings.dc_array_get_id(array, i);
        if (id > _lastSpecialContactId) {
          return id;
        }
        if (type == DeltaChatType.single &&
            count == 1 &&
            id == DeltaContactId.self) {
          return id;
        }
      }
      return null;
    } finally {
      _bindings.dc_array_unref(array);
    }
  }

  bool _messageIsOutgoing(ffi.Pointer<dc_msg_t> msgPtr) {
    final supportsSymbol = _supportsMessageIsOutgoing;
    if (supportsSymbol != false) {
      try {
        final isOutgoing = _bindings.dc_msg_is_outgoing(msgPtr) != 0;
        _supportsMessageIsOutgoing = true;
        return isOutgoing;
      } on Object catch (error) {
        if (error is! ArgumentError && error is! UnsupportedError) {
          rethrow;
        }
        _supportsMessageIsOutgoing = false;
      }
    }

    final state = _bindings.dc_msg_get_state(msgPtr);
    return state == DeltaMessageState.outPreparing ||
        state == DeltaMessageState.outDraft ||
        state == DeltaMessageState.outPending ||
        state == DeltaMessageState.outFailed ||
        state == DeltaMessageState.outDelivered ||
        state == DeltaMessageState.outMdnRcvd;
  }

  int? _getDownloadState(ffi.Pointer<dc_msg_t> msgPtr) {
    if (_supportsDownload == false) return null;
    try {
      final state = _bindings.dc_msg_get_download_state(msgPtr);
      _supportsDownload = true;
      return state;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsDownload = false;
      return null;
    }
  }

  int? _storedDownloadState(int id) {
    final message = _bindings.dc_get_msg(_context, id);
    if (message == ffi.nullptr) return null;
    try {
      return _getDownloadState(message);
    } finally {
      _bindings.dc_msg_unref(message);
    }
  }

  bool _getShowPadlock(ffi.Pointer<dc_msg_t> msgPtr) {
    if (_supportsMessageShowPadlock == false) {
      throw const DeltaOperationException(
        'Delta FFI missing required symbol dc_msg_get_showpadlock',
      );
    }
    try {
      final showPadlock = _bindings.dc_msg_get_showpadlock(msgPtr) != 0;
      _supportsMessageShowPadlock = true;
      return showPadlock;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsMessageShowPadlock = false;
      throw const DeltaOperationException(
        'Delta FFI missing required symbol dc_msg_get_showpadlock',
      );
    }
  }

  String? _getMessageError(ffi.Pointer<dc_msg_t> msgPtr) {
    if (_supportsResend == false) return null;
    try {
      final errorPtr = _bindings.dc_msg_get_error(msgPtr);
      _supportsResend = true;
      if (errorPtr == ffi.nullptr) return null;
      return _takeString(errorPtr, bindings: _bindings);
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsResend = false;
      return null;
    }
  }

  String? _getMessageHtml(ffi.Pointer<dc_msg_t> msgPtr) {
    if (_supportsMessageGetHtml == false) return null;
    try {
      final html = _cleanString(
        _takeString(_bindings.dc_msg_get_html(msgPtr), bindings: _bindings),
      );
      _supportsMessageGetHtml = true;
      return html;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsMessageGetHtml = false;
      return null;
    }
  }

  void _setMessageHtml(ffi.Pointer<dc_msg_t> msgPtr, String html) {
    if (_supportsMessageSetHtml == false) return;
    try {
      _withCString(html, (htmlPtr) {
        _bindings.dc_msg_set_html(msgPtr, htmlPtr);
      });
      _supportsMessageSetHtml = true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsMessageSetHtml = false;
    }
  }

  void _setOutgoingThread(
    ffi.Pointer<dc_msg_t> message,
    String? rfc724Mid,
    bool allowAutomaticThreading,
  ) {
    if (rfc724Mid == null) {
      if (!allowAutomaticThreading) _bindings.dc_msg_start_new_thread(message);
      return;
    }
    final accepted = _withCString(
      rfc724Mid,
      (rfc724MidPtr) => _bindings.dc_msg_set_reply_to_rfc724_mid(
        message,
        rfc724MidPtr,
      ),
    );
    if (accepted == 0) {
      throw DeltaOperationException(
        'Delta Core rejected RFC Message-ID reply target: $rfc724Mid',
      );
    }
  }

  Future<DeltaMessage?> getMessage(int messageId) async {
    final msgPtr = _bindings.dc_get_msg(_context, messageId);
    if (msgPtr == ffi.nullptr) {
      return null;
    }
    try {
      final viewType = _bindings.dc_msg_get_viewtype(msgPtr);
      final state = _bindings.dc_msg_get_state(msgPtr);
      final normalizedState =
          state == DeltaMessageState.undefined ? null : state;
      final text = _takeString(
        _bindings.dc_msg_get_text(msgPtr),
        bindings: _bindings,
      );
      final html = _getMessageHtml(msgPtr);
      final subject = _cleanString(
        _takeString(_bindings.dc_msg_get_subject(msgPtr), bindings: _bindings),
      );
      final chatId = _bindings.dc_msg_get_chat_id(msgPtr);
      final id = _bindings.dc_msg_get_id(msgPtr);
      final filePath = _cleanString(
        _takeString(_bindings.dc_msg_get_file(msgPtr), bindings: _bindings),
      );
      final fileName = _cleanString(
        _takeString(_bindings.dc_msg_get_filename(msgPtr), bindings: _bindings),
      );
      final fileMime = _cleanString(
        _takeString(_bindings.dc_msg_get_filemime(msgPtr), bindings: _bindings),
      );
      final fileBytes = _bindings.dc_msg_get_filebytes(msgPtr);
      final width = _bindings.dc_msg_get_width(msgPtr);
      final height = _bindings.dc_msg_get_height(msgPtr);
      final timestampSeconds = _bindings.dc_msg_get_timestamp(msgPtr);
      final timestamp = timestampSeconds == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              timestampSeconds * 1000,
              isUtc: true,
            ).toLocal();
      final isOutgoing = _messageIsOutgoing(msgPtr);
      final downloadState = _getDownloadState(msgPtr);
      final error = _getMessageError(msgPtr);
      final showPadlock = _getShowPadlock(msgPtr);
      final infoType = _deltaOptionalMessageInfoType.read(msgPtr);
      final fromId = _bindings.dc_msg_get_from_id(msgPtr);
      String? senderAddress;
      if (fromId > _zeroValue) {
        final contactPtr = _bindings.dc_get_contact(_context, fromId);
        if (contactPtr != ffi.nullptr) {
          try {
            senderAddress = _cleanString(
              _takeString(
                _bindings.dc_contact_get_addr(contactPtr),
                bindings: _bindings,
              ),
            );
          } finally {
            _bindings.dc_contact_unref(contactPtr);
          }
        }
      }
      return DeltaMessage(
        id: id,
        chatId: chatId,
        text: text,
        html: html,
        subject: subject,
        viewType: viewType,
        infoType: infoType,
        state: normalizedState,
        filePath: filePath,
        fileName: fileName,
        fileMime: fileMime,
        fileSize: fileBytes == 0 ? null : fileBytes,
        width: width == 0 ? null : width,
        height: height == 0 ? null : height,
        timestamp: timestamp,
        isOutgoing: isOutgoing,
        downloadState: downloadState,
        error: error,
        showPadlock: showPadlock,
        senderAddress: senderAddress,
      );
    } finally {
      _bindings.dc_msg_unref(msgPtr);
    }
  }

  Future<DeltaMessageStatus?> getMessageStatus(int messageId) async {
    _ensureState(_opened, 'get message status');
    if (messageId <= _zeroValue) return null;
    final msgPtr = _bindings.dc_get_msg(_context, messageId);
    if (msgPtr == ffi.nullptr) {
      return null;
    }
    try {
      final state = _bindings.dc_msg_get_state(msgPtr);
      final normalizedState =
          state == DeltaMessageState.undefined ? null : state;
      final timestampSeconds = _bindings.dc_msg_get_timestamp(msgPtr);
      final timestamp = timestampSeconds == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              timestampSeconds * 1000,
              isUtc: true,
            ).toLocal();
      return DeltaMessageStatus(
        id: _bindings.dc_msg_get_id(msgPtr),
        chatId: _bindings.dc_msg_get_chat_id(msgPtr),
        state: normalizedState,
        timestamp: timestamp,
        isOutgoing: _messageIsOutgoing(msgPtr),
        error: _getMessageError(msgPtr),
        showPadlock: _getShowPadlock(msgPtr),
      );
    } finally {
      _bindings.dc_msg_unref(msgPtr);
    }
  }

  Future<String?> getMessageMimeHeaders(int messageId) async {
    _ensureState(_opened, 'get message mime headers');
    if (messageId <= _zeroValue) return null;
    return _deltaOptionalMimeHeaders.read(_context, messageId, _bindings);
  }

  Future<DeltaOriginalRecipients?> getMessageOriginalRecipients(
    int messageId,
  ) async {
    _ensureState(_opened, 'get original recipients');
    if (messageId <= _zeroValue) return null;
    final read = loadDeltaLibrary().lookupFunction<
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, ffi.Uint32),
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, int)>(
      'axichat_dc_get_msg_original_recipients',
    );
    final raw = _takeString(read(_context, messageId), bindings: _bindings);
    if (raw == null) return null;
    final json = jsonDecode(raw);
    if (json case {'to': final List to, 'cc': final List cc}) {
      if (to.any((value) => value is! String) ||
          cc.any((value) => value is! String)) {
        throw const FormatException('Invalid original recipients.');
      }
      final toAddresses = List<String>.unmodifiable(to.cast<String>());
      final ccAddresses = List<String>.unmodifiable(cc.cast<String>());
      if (json['authors'] case final List authors) {
        if (authors.any((value) => value is! String)) {
          throw const FormatException('Invalid original authors.');
        }
        return DeltaOriginalRecipients.withAuthors(
          authors: List<String>.unmodifiable(authors.cast<String>()),
          fromName:
              json['fromName'] is String ? json['fromName'] as String : null,
          to: toAddresses,
          cc: ccAddresses,
        );
      }
      if (!json.containsKey('authors') &&
          (json['from'] == null || json['from'] is String)) {
        return DeltaOriginalRecipients(
          from: json['from'] as String?,
          to: toAddresses,
          cc: ccAddresses,
        );
      }
    }
    throw const FormatException('Invalid original recipients.');
  }

  Future<String?> getMessageReplyHeaders(int messageId) async {
    _ensureState(_opened, 'get message reply headers');
    if (messageId <= _zeroValue) return null;
    return _takeString(
      _bindings.axichat_dc_get_msg_reply_headers(_context, messageId),
      bindings: _bindings,
    );
  }

  Future<String?> getMessageInfo(int messageId) async {
    _ensureState(_opened, 'get message info');
    if (messageId <= _zeroValue) return null;
    return _deltaOptionalMsgInfo.read(_context, messageId, _bindings);
  }

  Future<String?> getMessageRfc724Mid(int messageId) async {
    _ensureState(_opened, 'get message RFC 724 Message-ID');
    if (messageId <= _zeroValue) return null;
    return _deltaOptionalMsgRfc724Mid.read(_context, messageId, _bindings);
  }

  Future<List<int>> getMessageIdsByRfc724Mid(int messageId) async {
    _ensureState(_opened, 'get message IDs by RFC 724 Message-ID');
    if (messageId <= _zeroValue) return const <int>[];
    return _deltaOptionalMsgIdsByRfc724Mid.read(_context, messageId, _bindings);
  }

  Future<String?> getMessageDebugInfo(int messageId) async {
    _ensureState(_opened, 'get message debug info');
    if (messageId <= _zeroValue) return null;
    return _deltaOptionalMsgDebugInfo.read(_context, messageId, _bindings);
  }

  Future<DeltaMessageRfc822Body?> getMessageRfc822Body(int messageId) async {
    _ensureState(_opened, 'get message RFC822 body');
    if (messageId <= _zeroValue ||
        DeltaDownloadState.isIncomplete(_storedDownloadState(messageId))) {
      return null;
    }
    return _deltaOptionalMsgRfc822Body.read(_context, messageId, _bindings);
  }

  Future<Map<String, Object?>> getProviderSpamState(int messageId) async {
    _ensureState(_opened, 'get provider spam state');
    if (messageId <= _zeroValue) {
      throw DeltaOperationException('Invalid message ID');
    }
    final read = loadDeltaLibrary().lookupFunction<
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, ffi.Uint32),
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>,
            int)>('axichat_dc_get_provider_spam_state');
    final raw = _takeString(read(_context, messageId), bindings: _bindings);
    if (raw == null) {
      throw DeltaOperationException('Provider spam state is unavailable');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['ok'] != true) {
      throw DeltaOperationException('Provider spam state is unavailable');
    }
    return _validatedProviderSpamState(decoded);
  }

  static Map<String, Object?> _validatedProviderSpamState(Object? value) {
    if (value is! Map ||
        value['spam'] is! bool ||
        value['move_failed'] is! bool ||
        value['can_move'] is! bool ||
        (value['pending_spam'] != null && value['pending_spam'] is! bool)) {
      throw DeltaOperationException('Provider spam state is unavailable');
    }
    return Map<String, Object?>.from(value);
  }

  Future<List<Map<String, Object?>>> getProviderSpamStates({
    required int afterMessageId,
    required int limit,
  }) async {
    _ensureState(_opened, 'get provider spam states');
    if (afterMessageId < 0 ||
        afterMessageId > 0xffffffff ||
        limit < 1 ||
        limit > 500) {
      throw DeltaOperationException('Invalid provider spam page');
    }
    final read = loadDeltaLibrary().lookupFunction<
        ffi.Pointer<ffi.Char> Function(
            ffi.Pointer<dc_context_t>, ffi.Uint32, ffi.Uint32),
        ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, int, int)>(
      'axichat_dc_get_provider_spam_states',
    );
    final raw =
        _takeString(read(_context, afterMessageId, limit), bindings: _bindings);
    if (raw == null) {
      throw DeltaOperationException('Provider spam states are unavailable');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map ||
        decoded['ok'] != true ||
        decoded['states'] is! List) {
      throw DeltaOperationException('Provider spam states are unavailable');
    }
    final values = decoded['states'] as List;
    if (values.length > limit) {
      throw DeltaOperationException('Invalid provider spam page');
    }
    final states = <Map<String, Object?>>[];
    var previousId = afterMessageId;
    for (final value in values) {
      final state = _validatedProviderSpamState(value);
      final messageId = state['message_id'];
      if (messageId is! int ||
          messageId <= previousId ||
          messageId > 0xffffffff) {
        throw DeltaOperationException('Invalid provider spam message identity');
      }
      previousId = messageId;
      states.add(state);
    }
    return states;
  }

  Future<void> queueProviderSpamMove(
    int messageId, {
    required bool spam,
  }) async {
    _ensureState(_opened, 'queue provider spam move');
    if (messageId <= _zeroValue) {
      throw DeltaOperationException('Invalid message ID');
    }
    final move = loadDeltaLibrary().lookupFunction<
        ffi.Int32 Function(ffi.Pointer<dc_context_t>, ffi.Uint32, ffi.Int32),
        int Function(ffi.Pointer<dc_context_t>, int,
            int)>('axichat_dc_queue_provider_spam_move');
    if (move(_context, messageId, spam ? 1 : 0) != 1) {
      throw DeltaOperationException('Provider spam move could not be queued');
    }
  }

  Future<String?> getMessageFullHtml(int messageId) async {
    _ensureState(_opened, 'get message full html');
    if (messageId <= _zeroValue) return null;
    return _cleanString(
      _takeString(
        _bindings.dc_get_msg_html(_context, messageId),
        bindings: _bindings,
      ),
    );
  }

  Future<Map<int, List<int>>> getUnreadMessageIdsByChat(
      {int? chatId, String? senderAddress}) async {
    _ensureState(_opened, 'get unread messages');
    if (chatId != null && (chatId <= 0 || senderAddress != null)) {
      throw ArgumentError.value(chatId);
    }
    final String? raw;
    if (senderAddress != null) {
      final read = loadDeltaLibrary().lookupFunction<
          ffi.Pointer<ffi.Char> Function(
              ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>),
          ffi.Pointer<ffi.Char> Function(
              ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Char>)>(
        'axichat_dc_get_unread_messages_from',
      );
      raw = _withCString(senderAddress,
          (ptr) => _takeString(read(_context, ptr), bindings: _bindings));
    } else {
      final read = loadDeltaLibrary().lookupFunction<
          ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, ffi.Uint32),
          ffi.Pointer<ffi.Char> Function(ffi.Pointer<dc_context_t>, int)>(
        'axichat_dc_get_unread_messages',
      );
      raw = _takeString(read(_context, chatId ?? 0), bindings: _bindings);
    }
    final result =
        _parseAxichatJsonResult(raw, operation: 'get unread messages');
    final byChat = <int, List<int>>{};
    if (result['rows'] case final List rows) {
      for (final row in rows) {
        if (row case [final int chatId, final int messageId]
            when chatId > 0 && messageId > 0) {
          (byChat[chatId] ??= []).add(messageId);
        } else {
          throw DeltaOperationException('Invalid unread message identity');
        }
      }
      return byChat;
    }
    throw DeltaOperationException('Invalid unread messages result');
  }

  Future<List<int>> getFreshMessageIds() async {
    if (_supportsFreshMsgs == false) return const [];
    try {
      final array = _bindings.dc_get_fresh_msgs(_context);
      _supportsFreshMsgs = true;
      if (array == ffi.nullptr) return const [];
      try {
        final count = _bindings.dc_array_get_cnt(array);
        final ids = <int>[];
        for (var i = 0; i < count; i++) {
          ids.add(_bindings.dc_array_get_id(array, i));
        }
        return ids;
      } finally {
        _bindings.dc_array_unref(array);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsFreshMsgs = false;
      return const [];
    }
  }

  Future<bool> probeFreshMessagesSupport() async {
    await getFreshMessageIds();
    return _supportsFreshMsgs == true;
  }

  Future<DeltaFreshMessageCount> getFreshMessageCountSafe(int chatId) async {
    if (_supportsFreshMsgCount == false) {
      return const DeltaFreshMessageCount.unsupported();
    }
    try {
      final count = _bindings.dc_get_fresh_msg_cnt(_context, chatId);
      _supportsFreshMsgCount = true;
      return DeltaFreshMessageCount(count: count, supported: true);
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsFreshMsgCount = false;
      return const DeltaFreshMessageCount.unsupported();
    }
  }

  Future<int> getFreshMessageCount(int chatId) async {
    final result = await getFreshMessageCountSafe(chatId);
    return result.count;
  }

  Future<bool> markNoticedChat(int chatId) async {
    if (_supportsMarkNoticed == false) return false;
    try {
      _bindings.dc_marknoticed_chat(_context, chatId);
      _supportsMarkNoticed = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsMarkNoticed = false;
      return false;
    }
  }

  Future<bool> markSeenMessages(List<int> messageIds) async {
    if (_supportsMarkSeen == false || messageIds.isEmpty) return false;
    final idsPointer = malloc<ffi.Uint32>(messageIds.length);
    try {
      for (var i = 0; i < messageIds.length; i++) {
        idsPointer[i] = messageIds[i];
      }
      _bindings.dc_markseen_msgs(_context, idsPointer, messageIds.length);
      _supportsMarkSeen = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsMarkSeen = false;
      return false;
    } finally {
      malloc.free(idsPointer);
    }
  }

  Future<bool> canDeleteMessages(List<int> messageIds) async =>
      _mailboxSelectionOperation(
          messageIds, 'axichat_dc_can_delete_mailbox_msgs');

  Future<bool> deleteMessages(List<int> messageIds) async =>
      _mailboxSelectionOperation(messageIds, 'axichat_dc_delete_msgs_checked');

  bool _mailboxSelectionOperation(List<int> messageIds, String symbol) {
    if (messageIds.isEmpty ||
        messageIds.any((id) => id <= 9 || id > 0xffffffff)) {
      return false;
    }
    final delete = loadDeltaLibrary().lookupFunction<
        ffi.Int32 Function(
            ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Uint32>, ffi.Size),
        int Function(ffi.Pointer<dc_context_t>, ffi.Pointer<ffi.Uint32>, int)>(
      symbol,
    );
    final idsPointer = malloc<ffi.Uint32>(messageIds.length);
    try {
      for (var i = 0; i < messageIds.length; i++) {
        idsPointer[i] = messageIds[i];
      }
      return delete(_context, idsPointer, messageIds.length) == 1;
    } finally {
      malloc.free(idsPointer);
    }
  }

  Future<bool> forwardMessages({
    required List<int> messageIds,
    required int toChatId,
  }) async {
    if (_supportsForward == false || messageIds.isEmpty) return false;
    final idsPointer = malloc<ffi.Uint32>(messageIds.length);
    try {
      for (var i = 0; i < messageIds.length; i++) {
        idsPointer[i] = messageIds[i];
      }
      _bindings.dc_forward_msgs(
        _context,
        idsPointer,
        messageIds.length,
        toChatId,
      );
      _supportsForward = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsForward = false;
      return false;
    } finally {
      malloc.free(idsPointer);
    }
  }

  Future<bool> setDraft({required int chatId, DeltaMessage? message}) async {
    if (_supportsDraft == false) return false;
    try {
      if (message == null) {
        _bindings.dc_set_draft(_context, chatId, ffi.nullptr);
      } else {
        final filePath = message.filePath?.trim();
        final hasFile = filePath != null && filePath.isNotEmpty;
        final resolvedViewType = message.viewType ??
            (hasFile ? DeltaMessageType.file : DeltaMessageType.text);
        final msg = _bindings.dc_msg_new(_context, resolvedViewType);
        if (msg == ffi.nullptr) return false;
        try {
          final text = message.text;
          if (text != null) {
            _withCString(text, (textPtr) {
              _bindings.dc_msg_set_text(msg, textPtr);
            });
          }
          final normalizedHtml = message.html?.trim();
          if (normalizedHtml != null && normalizedHtml.isNotEmpty) {
            _setMessageHtml(msg, normalizedHtml);
          }
          final normalizedSubject = message.subject?.trim();
          if (normalizedSubject != null && normalizedSubject.isNotEmpty) {
            _withCString(normalizedSubject, (subjectPtr) {
              _bindings.dc_msg_set_subject(msg, subjectPtr);
            });
          }
          if (filePath != null && filePath.isNotEmpty) {
            _setFileForMessage(
              msg,
              filePath: filePath,
              fileName: message.fileName,
              mimeType: message.fileMime,
            );
          }
          _bindings.dc_set_draft(_context, chatId, msg);
        } finally {
          _bindings.dc_msg_unref(msg);
        }
      }
      _supportsDraft = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsDraft = false;
      return false;
    }
  }

  Future<DeltaMessage?> getDraft(int chatId) async {
    if (_supportsDraft == false) return null;
    try {
      final msgPtr = _bindings.dc_get_draft(_context, chatId);
      _supportsDraft = true;
      if (msgPtr == ffi.nullptr) return null;
      try {
        final text = _takeString(
          _bindings.dc_msg_get_text(msgPtr),
          bindings: _bindings,
        );
        final html = _getMessageHtml(msgPtr);
        final subject = _cleanString(
          _takeString(
            _bindings.dc_msg_get_subject(msgPtr),
            bindings: _bindings,
          ),
        );
        final viewType = _bindings.dc_msg_get_viewtype(msgPtr);
        final id = _bindings.dc_msg_get_id(msgPtr);
        final filePath = _cleanString(
          _takeString(_bindings.dc_msg_get_file(msgPtr), bindings: _bindings),
        );
        final fileName = _cleanString(
          _takeString(
            _bindings.dc_msg_get_filename(msgPtr),
            bindings: _bindings,
          ),
        );
        final fileMime = _cleanString(
          _takeString(
            _bindings.dc_msg_get_filemime(msgPtr),
            bindings: _bindings,
          ),
        );
        final infoType = _deltaOptionalMessageInfoType.read(msgPtr);
        final fileBytes = _bindings.dc_msg_get_filebytes(msgPtr);
        final width = _bindings.dc_msg_get_width(msgPtr);
        final height = _bindings.dc_msg_get_height(msgPtr);
        return DeltaMessage(
          id: id,
          chatId: chatId,
          text: text,
          html: html,
          subject: subject,
          viewType: viewType,
          infoType: infoType,
          filePath: filePath,
          fileName: fileName,
          fileMime: fileMime,
          fileSize: fileBytes == _zeroValue ? null : fileBytes,
          width: width == _zeroValue ? null : width,
          height: height == _zeroValue ? null : height,
        );
      } finally {
        _bindings.dc_msg_unref(msgPtr);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsDraft = false;
      return null;
    }
  }

  Future<List<int>> searchMessages({
    required int chatId,
    required String query,
  }) async {
    if (_supportsSearch == false) return const [];
    try {
      final array = _withCString(query, (queryPtr) {
        return _bindings.dc_search_msgs(_context, chatId, queryPtr);
      });
      _supportsSearch = true;
      if (array == ffi.nullptr) return const [];
      try {
        final count = _bindings.dc_array_get_cnt(array);
        final ids = <int>[];
        for (var i = 0; i < count; i++) {
          ids.add(_bindings.dc_array_get_id(array, i));
        }
        return ids;
      } finally {
        _bindings.dc_array_unref(array);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsSearch = false;
      return const [];
    }
  }

  Future<bool> setChatVisibility({
    required int chatId,
    required int visibility,
  }) async {
    if (_supportsVisibility == false) return false;
    try {
      _bindings.dc_set_chat_visibility(_context, chatId, visibility);
      _supportsVisibility = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsVisibility = false;
      return false;
    }
  }

  Future<bool> downloadFullMessage(int messageId) async {
    if (_supportsDownload == false) return false;
    try {
      final state = _storedDownloadState(messageId);
      if (state == null || state == DeltaDownloadState.undecipherable) {
        return false;
      }
      if (state == DeltaDownloadState.done ||
          state == DeltaDownloadState.inProgress) {
        return true;
      }
      _bindings.dc_download_full_msg(_context, messageId);
      _supportsDownload = true;
      return true;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsDownload = false;
      return false;
    }
  }

  Future<bool> resendMessages(
    List<int> messageIds, {
    Future<void> Function()? beforeSubmit,
  }) async {
    if (_supportsResend == false || messageIds.isEmpty) return false;
    final idsPointer = malloc<ffi.Uint32>(messageIds.length);
    try {
      for (var i = 0; i < messageIds.length; i++) {
        idsPointer[i] = messageIds[i];
      }
      if (beforeSubmit != null) {
        await beforeSubmit();
        _ensureState(_opened, 'resend messages');
      }
      final result = _bindings.dc_resend_msgs(
        _context,
        idsPointer,
        messageIds.length,
      );
      _supportsResend = true;
      return result != 0;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsResend = false;
      return false;
    } finally {
      malloc.free(idsPointer);
    }
  }

  Future<List<int>> getContactIds({int flags = 0, String? query}) async {
    if (_supportsContactList == false) return const [];
    ffi.Pointer<ffi.Char> queryPtr = ffi.nullptr;
    try {
      if (query != null && query.isNotEmpty) {
        queryPtr = _toCString(query);
      }
      final array = _bindings.dc_get_contacts(_context, flags, queryPtr);
      _supportsContactList = true;
      if (array == ffi.nullptr) return const [];
      try {
        final count = _bindings.dc_array_get_cnt(array);
        final ids = <int>[];
        for (var i = 0; i < count; i++) {
          ids.add(_bindings.dc_array_get_id(array, i));
        }
        return ids;
      } finally {
        _bindings.dc_array_unref(array);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsContactList = false;
      return const [];
    } finally {
      if (queryPtr != ffi.nullptr) {
        malloc.free(queryPtr);
      }
    }
  }

  Future<List<int>> getBlockedContactIds() async {
    if (_supportsContactList == false) return const [];
    try {
      final array = _bindings.dc_get_blocked_contacts(_context);
      _supportsContactList = true;
      if (array == ffi.nullptr) return const [];
      try {
        final count = _bindings.dc_array_get_cnt(array);
        final ids = <int>[];
        for (var i = 0; i < count; i++) {
          ids.add(_bindings.dc_array_get_id(array, i));
        }
        return ids;
      } finally {
        _bindings.dc_array_unref(array);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsContactList = false;
      return const [];
    }
  }

  Future<bool> deleteContact(int contactId) async {
    if (_supportsContactList == false) return false;
    try {
      final result = _bindings.dc_delete_contact(_context, contactId);
      _supportsContactList = true;
      return result != 0;
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsContactList = false;
      return false;
    }
  }

  Future<int> sendTextWithQuote({
    required int chatId,
    required String message,
    required int quotedMessageId,
    String? subject,
    String? html,
    bool forcePlaintext = false,
    bool skipAutocrypt = false,
  }) async {
    if (_supportsQuote == false) {
      return sendText(
        chatId: chatId,
        message: message,
        subject: subject,
        html: html,
        forcePlaintext: forcePlaintext,
        skipAutocrypt: skipAutocrypt,
      );
    }
    _ensureState(_opened, _deltaSendQuotedOperation);
    final deltaMessage = _bindings.dc_msg_new(_context, DeltaMessageType.text);
    if (deltaMessage == ffi.nullptr) {
      throw const DeltaAllocationException(_deltaMessageAllocationError);
    }
    try {
      _withCString(message, (msgPtr) {
        _bindings.dc_msg_set_text(deltaMessage, msgPtr);
      });
      final normalizedHtml = html?.trim();
      if (normalizedHtml != null && normalizedHtml.isNotEmpty) {
        _setMessageHtml(deltaMessage, normalizedHtml);
      }
      final normalizedSubject = subject?.trim();
      if (normalizedSubject != null && normalizedSubject.isNotEmpty) {
        _withCString(normalizedSubject, (subjectPtr) {
          _bindings.dc_msg_set_subject(deltaMessage, subjectPtr);
        });
      }

      final quotedMsg = _bindings.dc_get_msg(_context, quotedMessageId);
      if (quotedMsg != ffi.nullptr) {
        try {
          _bindings.dc_msg_set_quote(deltaMessage, quotedMsg);
          _supportsQuote = true;
        } on Object catch (error) {
          if (error is! ArgumentError && error is! UnsupportedError) rethrow;
          _supportsQuote = false;
        } finally {
          _bindings.dc_msg_unref(quotedMsg);
        }
      }

      _applySendOptions(
        deltaMessage,
        operation: _deltaSendQuotedOperation,
        forcePlaintext: forcePlaintext,
        skipAutocrypt: skipAutocrypt,
      );
      final msgId = _bindings.dc_send_msg(_context, chatId, deltaMessage);
      _ensurePositive(msgId, _deltaSendQuotedOperation, _lastError);
      return msgId;
    } finally {
      _bindings.dc_msg_unref(deltaMessage);
    }
  }

  Future<int?> getReplyParentId(int messageId) async {
    _ensureState(_opened, 'get reply parent');
    if (messageId <= _zeroValue) return null;
    final message = _bindings.dc_get_msg(_context, messageId);
    if (message == ffi.nullptr) return null;
    try {
      if (_bindings.dc_msg_has_reply_parent(message) == 0) return null;
      final parent = _bindings.dc_msg_get_parent(message);
      if (parent == ffi.nullptr) return null;
      try {
        final parentId = _bindings.dc_msg_get_id(parent);
        return parentId > _zeroValue ? parentId : null;
      } finally {
        _bindings.dc_msg_unref(parent);
      }
    } finally {
      _bindings.dc_msg_unref(message);
    }
  }

  Future<DeltaQuotedMessage?> getQuotedMessage(int messageId) async {
    if (_supportsQuote == false) return null;
    final msgPtr = _bindings.dc_get_msg(_context, messageId);
    if (msgPtr == ffi.nullptr) return null;
    try {
      if (_bindings.dc_msg_has_reply_parent(msgPtr) == 0) return null;
      final quotedMsgPtr = _bindings.dc_msg_get_parent(msgPtr);
      _supportsQuote = true;
      if (quotedMsgPtr == ffi.nullptr) {
        final quotedText = _takeString(
          _bindings.dc_msg_get_quoted_text(msgPtr),
          bindings: _bindings,
        );
        if (quotedText == null || quotedText.isEmpty) return null;
        return DeltaQuotedMessage(text: quotedText);
      }
      try {
        final quotedId = _bindings.dc_msg_get_id(quotedMsgPtr);
        final quotedText = _takeString(
          _bindings.dc_msg_get_text(quotedMsgPtr),
          bindings: _bindings,
        );
        return DeltaQuotedMessage(id: quotedId, text: quotedText);
      } finally {
        _bindings.dc_msg_unref(quotedMsgPtr);
      }
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      _supportsQuote = false;
      return null;
    } finally {
      _bindings.dc_msg_unref(msgPtr);
    }
  }

  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    _closed = true;
    final opening = _activeOpen;
    if (opening != null) {
      try {
        await opening;
      } on DeltaSafeException {
      }
    }
    final configuration = _activeConfiguration;
    if (configuration != null) {
      await _nativeShutdownStep('configuration cancellation',
          stopOngoingProcess, _onShutdownProgress);
      try {
        await configuration;
      } on DeltaSafeException {
      }
    }
    final idleEventLoopDisposal = _idleEventLoopDisposal;
    final eventLoop = _eventLoop;
    _eventLoop = null;
    eventLoop?.requestStop();
    final activeFetch = _activeBackgroundFetch;
    DeltaSafeException? operationError;
    StackTrace? operationStackTrace;
    try {
      await _signalActiveBackgroundFetch(activeFetch);
    } finally {
      try {
        if (_accountsOwner == null) {
          await _nativeShutdownStep('context IO stop',
              () => _setIoRunning(false), _onShutdownProgress);
        }
      } finally {
        try {
          await _awaitActiveBackgroundFetch(activeFetch);
        } on DeltaSafeException catch (error, stackTrace) {
          operationError = error;
          operationStackTrace = stackTrace;
        }
      }
    }
    await _nativeShutdownStep('context event waiter drain', () async {
      await idleEventLoopDisposal;
      await eventLoop?.dispose();
    }, _onShutdownProgress);
    _opened = false;
    _finalizer?.detach(this);
    _bindings.dc_context_unref(_context);
    if (operationError != null) {
      Error.throwWithStackTrace(operationError, operationStackTrace!);
    }
  }

  Future<void> _disposeIdleEventLoop(_DeltaEventLoop eventLoop) async {
    final activeDisposal = _idleEventLoopDisposal;
    if (activeDisposal != null) {
      await activeDisposal;
    }
    if (!identical(_eventLoop, eventLoop) || eventLoop.hasListener) {
      return;
    }
    _eventLoop = null;
    eventLoop.requestStop();
    final disposal = eventLoop.dispose();
    _idleEventLoopDisposal = disposal;
    try {
      await disposal;
    } finally {
      if (identical(_idleEventLoopDisposal, disposal)) {
        _idleEventLoopDisposal = null;
      }
    }
  }

  Future<void> _signalActiveBackgroundFetch(Future<bool>? activeFetch) async {
    if (activeFetch == null) return;
    while (identical(_activeBackgroundFetch, activeFetch)) {
      try {
        final stopped = _bindings.axichat_dc_context_stop_background_fetch(
          _context,
        );
        if (stopped != 0) return;
      } on ArgumentError {
        return;
      } on UnsupportedError {
        return;
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _awaitActiveBackgroundFetch(Future<bool>? activeFetch) async {
    if (activeFetch == null) return;
    try {
      await activeFetch;
    } finally {
      if (identical(_activeBackgroundFetch, activeFetch)) {
        _activeBackgroundFetch = null;
      }
    }
  }

  Future<void> _setConfig(String key, String value) async {
    final result = _withCString(key, (keyPtr) {
      return _withCString(value, (valuePtr) {
        return _bindings.dc_set_config(_context, keyPtr, valuePtr);
      });
    });
    _ensureSuccess(result, 'set config $key', _lastError);
  }

  Future<void> startImex({
    required int mode,
    required String path,
    String? passphrase,
  }) async {
    if (mode == DeltaImexMode.exportSelfKeys) {
      throw const DeltaOperationException('Unprotected private key export is disabled.');
    }
    final trimmedPassphrase = passphrase?.trim();
    if (mode == DeltaImexMode.exportBackup &&
        (trimmedPassphrase == null ||
            trimmedPassphrase.isEmpty ||
            trimmedPassphrase.contains('\u0000'))) {
      throw const DeltaOperationException(
        'Database backup requires a valid passphrase.',
      );
    }
    _ensureState(_opened && !_closed, 'start import/export');
    final trimmedPath = path.trim();
    if (trimmedPath.isEmpty) {
      throw const DeltaOperationException(
        'Failed to start import/export: empty path',
      );
    }
    try {
      _withCString(trimmedPath, (pathPtr) {
        if (trimmedPassphrase == null || trimmedPassphrase.isEmpty) {
          _bindings.dc_imex(_context, mode, pathPtr, ffi.nullptr);
          return;
        }
        _withSecret(trimmedPassphrase, (passphrasePtr) {
          _bindings.dc_imex(_context, mode, pathPtr, passphrasePtr);
        });
      });
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      throw const DeltaOperationException(
        'Delta FFI missing required symbol dc_imex',
      );
    }
  }

  Future<void> stopOngoingProcess() async {
    _ensureState(_opened, 'stop ongoing process');
    try {
      _bindings.dc_stop_ongoing_process(_context);
    } on Object catch (error) {
      if (error is! ArgumentError && error is! UnsupportedError) rethrow;
      throw const DeltaOperationException(
        'Delta FFI missing required symbol dc_stop_ongoing_process',
      );
    }
  }

  bool? _maybeIsOpen() {
    try {
      return _bindings.dc_context_is_open(_context) != 0;
    } on Object {
      return null;
    }
  }

  String? _lastError() =>
      _takeString(_bindings.dc_get_last_error(_context), bindings: _bindings);

  int connectivity() => _bindings.dc_get_connectivity(_context);

  String? connectivityDetails() =>
      _deltaOptionalConnectivityHtml.read(_context, _bindings);

  void _setFileForMessage(
    ffi.Pointer<dc_msg_t> message, {
    required String filePath,
    String? fileName,
    String? mimeType,
  }) {
    final namePointer = fileName == null || fileName.isEmpty
        ? ffi.nullptr
        : _toCString(fileName);
    final mimePointer = mimeType == null || mimeType.isEmpty
        ? ffi.nullptr
        : _toCString(mimeType);
    try {
      _withCString(filePath, (filePtr) {
        _bindings.dc_msg_set_file_and_deduplicate(
          message,
          filePtr,
          namePointer,
          mimePointer,
        );
      });
    } finally {
      if (namePointer != ffi.nullptr) {
        malloc.free(namePointer);
      }
      if (mimePointer != ffi.nullptr) {
        malloc.free(mimePointer);
      }
    }
  }

  void _applySendOptions(
    ffi.Pointer<dc_msg_t> message, {
    required String operation,
    required bool forcePlaintext,
    required bool skipAutocrypt,
  }) {
    if (forcePlaintext) {
      try {
        _bindings.dc_msg_force_plaintext(message);
      } on Object catch (error) {
        if (error is! ArgumentError && error is! UnsupportedError) rethrow;
        throw DeltaOperationException(
          'Delta FFI missing required symbol dc_msg_force_plaintext '
          'for $operation',
        );
      }
    }
    if (skipAutocrypt) {
      try {
        _bindings.dc_msg_skip_autocrypt(message);
      } on Object catch (error) {
        if (error is! ArgumentError && error is! UnsupportedError) rethrow;
        throw DeltaOperationException(
          'Delta FFI missing required symbol dc_msg_skip_autocrypt '
          'for $operation',
        );
      }
    }
  }
}

class DeltaAccountsHandle implements ffi.Finalizable {
  DeltaAccountsHandle._(
    this._bindings,
    this._accounts, {
    required this._finalizer,
    required this._contextFinalizer,
    required this._backgroundFetchRunner,
    required this._contextBackgroundFetchRunner,
    required this._onShutdownProgress,
  }) {
    _finalizer?.attach(this, _accounts.cast(), detach: this);
  }

  final DeltaChatBindings _bindings;
  final ffi.Pointer<dc_accounts_t> _accounts;
  final ffi.NativeFinalizer? _finalizer;
  final ffi.NativeFinalizer? _contextFinalizer;
  final DeltaBackgroundFetchRunner _backgroundFetchRunner;
  final DeltaContextBackgroundFetchRunner _contextBackgroundFetchRunner;
  final void Function(String)? _onShutdownProgress;

  _DeltaEventLoop? _eventLoop;
  Future<void>? _idleEventLoopDisposal;
  Future<bool>? _activeBackgroundFetch;
  Future<void> _ioOperations = Future<void>.value();
  Future<bool>? _activeRemoval;
  Future<void>? _disposeFuture;
  Set<int>? _pendingIoStarts;
  bool _disposed = false;

  Future<int> migrateAccount(String databasePath) async {
    final migrated = _withCString(databasePath, (dbPtr) {
      return _bindings.dc_accounts_migrate_account(_accounts, dbPtr);
    });
    if (migrated == 0) {
      throw const DeltaAllocationException(
        'Failed to migrate Delta account into accounts storage',
      );
    }
    return migrated;
  }

  Future<List<int>> accountIds() async {
    final array = _bindings.dc_accounts_get_all(_accounts);
    if (array == ffi.nullptr) {
      return const <int>[];
    }
    try {
      final count = _bindings.dc_array_get_cnt(array);
      if (count <= 0) {
        return const <int>[];
      }
      final ids = <int>[];
      for (var i = 0; i < count; i++) {
        ids.add(_bindings.dc_array_get_id(array, i));
      }
      return ids;
    } finally {
      _bindings.dc_array_unref(array);
    }
  }

  Future<int> addClosedAccount() async {
    final accountId = _bindings.dc_accounts_add_closed_account(_accounts);
    if (accountId == 0) {
      throw const DeltaAllocationException('Failed to allocate Delta account');
    }
    return accountId;
  }

  Future<bool> removeAccount(int accountId) async {
    _ensureState(!_disposed && _activeRemoval == null, 'remove account');
    final operation = _runNativeAccountRemoval(_accounts.address, accountId);
    _activeRemoval = operation;
    try {
      return await operation;
    } finally {
      if (identical(_activeRemoval, operation)) _activeRemoval = null;
    }
  }

  DeltaContextHandle contextFor(int accountId) {
    final ctx = _bindings.dc_accounts_get_account(_accounts, accountId);
    if (ctx == ffi.nullptr) {
      throw DeltaAccountUnavailableException(accountId);
    }
    return DeltaContextHandle._accountReference(
      _bindings,
      ctx,
      this,
      accountId,
      _contextBackgroundFetchRunner,
      _onShutdownProgress,
      _contextFinalizer,
    );
  }

  Stream<DeltaCoreEvent> events() {
    if (_disposed) {
      return const Stream<DeltaCoreEvent>.empty();
    }
    return _ensureEventStream();
  }

  Stream<DeltaCoreEvent> eventsFor(int accountId) {
    if (_disposed) {
      return const Stream<DeltaCoreEvent>.empty();
    }
    final stream = _ensureEventStream();
    return stream.where((event) => event.accountId == accountId);
  }

  Future<void> startIo() async {
    _ensureState(!_disposed, 'start accounts IO');
    await _setIoRunning(true);
  }

  Future<void> stopIo() async {
    final activeFetch = _activeBackgroundFetch;
    try {
      await _signalActiveBackgroundFetch(activeFetch);
    } finally {
      try {
        await _setIoRunning(false);
      } finally {
        await _awaitActiveBackgroundFetch(activeFetch);
      }
    }
  }

  Future<void> _setIoRunning(bool start, {bool retryOnly = false}) {
    final previous = _ioOperations;
    final operation = () async {
      await previous;
      final pending = _pendingIoStarts;
      if (!start) {
        if (pending == null) return;
        await _runNativeIo(_accounts.address, accounts: true, start: false);
        _pendingIoStarts = null;
        return;
      }
      if (_disposed) return;
      if (pending == null) {
        if (retryOnly) return;
        final result = await _runNativeOperation(
          _accounts.address,
          _NativeOperation.startIo,
          accounts: true,
        );
        if (result.isEmpty) {
          _pendingIoStarts = <int>{};
        } else if (result.startsWith('[')) {
          _pendingIoStarts = (jsonDecode(result) as List).cast<int>().toSet();
        } else {
          throw DeltaOperationException(result);
        }
        return;
      }
      for (final accountId in pending.toList()) {
        final done = await _runNativeBooleanOperation(
          _accounts.address,
          _NativeOperation.retryAccountIo,
          accounts: true,
          argument: accountId,
        );
        if (done) pending.remove(accountId);
      }
    }();
    _ioOperations = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return operation;
  }

  Future<void> maybeNetworkAvailable() async {
    _ensureState(!_disposed, 'notify accounts network availability');
    _bindings.dc_accounts_maybe_network(_accounts);
    if (_pendingIoStarts?.isNotEmpty == true) {
      await _setIoRunning(true, retryOnly: true);
    }
  }

  Future<void> maybeNetworkLost() async {
    _bindings.dc_accounts_maybe_network_lost(_accounts);
  }

  Future<bool> backgroundFetch(Duration timeout) async {
    if (_disposed) return false;
    final active = _activeBackgroundFetch;
    if (active != null) {
      return active;
    }
    final timeoutSeconds = timeout.inSeconds;
    if (timeoutSeconds <= 2) {
      return false;
    }
    final task = Future<bool>.sync(
      () => _backgroundFetchRunner(
        accountsAddress: _accounts.address,
        timeoutSeconds: timeoutSeconds,
      ),
    );
    _activeBackgroundFetch = task;
    try {
      return await task;
    } finally {
      if (identical(_activeBackgroundFetch, task)) {
        _activeBackgroundFetch = null;
      }
    }
  }

  Future<void> cancelBackgroundFetch() async {
    final activeFetch = _activeBackgroundFetch;
    await _signalActiveBackgroundFetch(activeFetch);
  }

  Future<void> setPushDeviceToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;
    _withCString(trimmed, (tokenPtr) {
      _bindings.dc_accounts_set_push_device_token(_accounts, tokenPtr);
    });
  }

  Future<void> dispose() => _disposeFuture ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    final idleEventLoopDisposal = _idleEventLoopDisposal;
    final eventLoop = _eventLoop;
    _eventLoop = null;
    eventLoop?.requestStop();
    final activeFetch = _activeBackgroundFetch;
    final activeRemoval = _activeRemoval;
    await _signalActiveBackgroundFetch(activeFetch);
    DeltaSafeException? operationError;
    StackTrace? operationStackTrace;
    try {
      await Future.wait<void>([
        _awaitActiveBackgroundFetch(activeFetch),
        if (activeRemoval != null) activeRemoval.then<void>((_) {}),
      ]);
    } on DeltaSafeException catch (error, stackTrace) {
      operationError = error;
      operationStackTrace = stackTrace;
    }
    await _nativeShutdownStep(
        'accounts IO stop', () => _setIoRunning(false), _onShutdownProgress);
    await _nativeShutdownStep('accounts event waiter drain', () async {
      await idleEventLoopDisposal;
      await eventLoop?.dispose();
    }, _onShutdownProgress);
    _finalizer?.detach(this);
    _bindings.dc_accounts_unref(_accounts);
    if (operationError != null) {
      Error.throwWithStackTrace(operationError, operationStackTrace!);
    }
  }

  Future<void> _signalActiveBackgroundFetch(Future<bool>? activeFetch) async {
    if (activeFetch == null) return;
    while (identical(_activeBackgroundFetch, activeFetch)) {
      final stopped = _bindings.axichat_dc_accounts_stop_background_fetch(
        _accounts,
      );
      if (stopped != 0) return;
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _awaitActiveBackgroundFetch(Future<bool>? activeFetch) async {
    if (activeFetch == null) return;
    try {
      await activeFetch;
    } finally {
      if (identical(_activeBackgroundFetch, activeFetch)) {
        _activeBackgroundFetch = null;
      }
    }
  }

  Stream<DeltaCoreEvent> _ensureEventStream() {
    _eventLoop ??= _DeltaEventLoop(
      emitterFactory: () => _bindings.dc_accounts_get_event_emitter(_accounts),
      debugLabel: 'accounts',
      onIdle: _disposeIdleEventLoop,
    );
    return _eventLoop!.stream;
  }

  Future<void> _disposeIdleEventLoop(_DeltaEventLoop eventLoop) async {
    final activeDisposal = _idleEventLoopDisposal;
    if (activeDisposal != null) {
      await activeDisposal;
    }
    if (!identical(_eventLoop, eventLoop) || eventLoop.hasListener) {
      return;
    }
    _eventLoop = null;
    eventLoop.requestStop();
    final disposal = eventLoop.dispose();
    _idleEventLoopDisposal = disposal;
    try {
      await disposal;
    } finally {
      if (identical(_idleEventLoopDisposal, disposal)) {
        _idleEventLoopDisposal = null;
      }
    }
  }
}

class DeltaCoreEvent {
  const DeltaCoreEvent({
    required this.type,
    required this.data1,
    required this.data2,
    this.data1Text,
    this.data2Text,
    this.accountId,
  });

  final int type;
  final int data1;
  final int data2;
  final String? data1Text;
  final String? data2Text;
  final int? accountId;
}

class DeltaChat {
  const DeltaChat({
    required this.id,
    this.name,
    this.contactAddress,
    this.contactId,
    this.contactName,
    this.type,
  });

  final int id;
  final String? name;
  final String? contactAddress;
  final int? contactId;
  final String? contactName;
  final int? type;
}

class DeltaChatSendCapabilities {
  const DeltaChatSendCapabilities({
    required this.exists,
    this.canSend,
    this.isEncrypted,
  });

  final bool exists;
  final bool? canSend;
  final bool? isEncrypted;

  bool get isSendable => exists && canSend != false;

  bool get isEncryptedAndSendable =>
      exists && isEncrypted == true && canSend != false;
}

class DeltaContact {
  const DeltaContact({required this.id, this.address, this.name});

  final int id;
  final String? address;
  final String? name;
}

class DeltaOriginalRecipients {
  const DeltaOriginalRecipients(
      {String? from, required this.to, required this.cc, this.fromName})
      : _singleAuthor = from,
        _authors = const [];

  const DeltaOriginalRecipients.withAuthors({
    required this._authors,
    required this.to,
    required this.cc,
    this.fromName,
  })  : _singleAuthor = null;

  final List<String> _authors;
  final String? _singleAuthor;
  List<String> get authors => switch (_singleAuthor) {
        final String author => [author],
        null => _authors,
      };
  String? get from => authors.singleOrNull;
  final String? fromName;
  final List<String> to;
  final List<String> cc;
}

class DeltaMessage {
  const DeltaMessage({
    required this.id,
    required this.chatId,
    this.text,
    this.html,
    this.subject,
    this.viewType,
    this.infoType,
    this.state,
    this.filePath,
    this.fileName,
    this.fileMime,
    this.fileSize,
    this.width,
    this.height,
    this.timestamp,
    this.isOutgoing = false,
    this.downloadState,
    this.error,
    this.showPadlock = false,
    this.senderAddress,
  });

  final int id;
  final int chatId;
  final String? text;
  final String? html;
  final String? subject;
  final int? viewType;
  final int? infoType;
  final int? state;
  final String? filePath;
  final String? fileName;
  final String? fileMime;
  final int? fileSize;
  final int? width;
  final int? height;
  final DateTime? timestamp;
  final bool isOutgoing;
  final int? downloadState;
  final String? error;
  final bool showPadlock;
  final String? senderAddress;

  bool get hasFile => filePath != null && filePath!.isNotEmpty;

  bool get isEncryptionStatusSystemMessage =>
      infoType == DeltaMessageInfo.chatE2ee ||
      infoType == DeltaMessageInfo.protectionEnabled;

  bool get downloadIncomplete => DeltaDownloadState.isIncomplete(downloadState);

  bool get needsDownload =>
      downloadState == DeltaDownloadState.available ||
      downloadState == DeltaDownloadState.failure;
}

class DeltaMessageStatus {
  const DeltaMessageStatus({
    required this.id,
    required this.chatId,
    this.state,
    this.timestamp,
    this.isOutgoing = false,
    this.error,
    this.showPadlock = false,
  });

  final int id;
  final int chatId;
  final int? state;
  final DateTime? timestamp;
  final bool isOutgoing;
  final String? error;
  final bool showPadlock;
}

class DeltaMessageRfc822Body {
  const DeltaMessageRfc822Body({
    this.plainText,
    this.htmlBody,
    this.attachmentQuote,
    this.plainSections = const [],
    this.htmlSections = const [],
    this.isMixedBody = false,
    this.isOriginalEnvelope = false,
  });

  factory DeltaMessageRfc822Body.fromJson(Map<String, Object?> json) {
    if (json['ok'] != true) return const DeltaMessageRfc822Body();
    List<({String text, bool html})> sections(Object? value) {
      if (value is! List) return const [];
      return [
        for (final section in value)
          switch (section) {
            {'htmlBody': final String html} => (text: html, html: true),
            {'plainText': final String plain} => (text: plain, html: false),
            _ => throw const FormatException('Invalid MIME body section.'),
          },
      ];
    }

    final plain = sections(json['plainSections']);
    final html = sections(json['htmlSections']);
    return DeltaMessageRfc822Body(
      plainText: json['plainText'] is String
          ? json['plainText'] as String
          : plain.where((part) => !part.html).firstOrNull?.text,
      htmlBody: json['htmlBody'] is String
          ? json['htmlBody'] as String
          : html.where((part) => part.html).firstOrNull?.text,
      attachmentQuote: json['attachmentQuote'] as String?,
      plainSections: plain,
      htmlSections: html,
      isMixedBody:
          json['isMixedBody'] == true || plain.isNotEmpty || html.isNotEmpty,
      isOriginalEnvelope: json['originalEnvelope'] == true,
    );
  }

  final String? plainText;
  final String? htmlBody;

  final String? attachmentQuote;
  final List<({String text, bool html})> plainSections;
  final List<({String text, bool html})> htmlSections;
  final bool isMixedBody;
  final bool isOriginalEnvelope;

  List<Map<String, String>> get encodedPlainSections => [
        for (final part in plainSections)
          {if (part.html) 'htmlBody': part.text else 'plainText': part.text},
      ];

  bool get isAvailable => plainText != null || htmlBody != null || isMixedBody;

  bool get hasBody =>
      plainText?.trim().isNotEmpty == true ||
      htmlBody?.trim().isNotEmpty == true ||
      plainSections.any((part) => part.text.isNotEmpty) ||
      htmlSections.any((part) => part.text.isNotEmpty);
}

class DeltaQuotedMessage {
  const DeltaQuotedMessage({this.id, this.text});

  final int? id;
  final String? text;
}

class _DeltaEventLoop {
  _DeltaEventLoop({
    required this._emitterFactory,
    required this._debugLabel,
    required this._onIdle,
  });
  final ffi.Pointer<dc_event_emitter_t> Function() _emitterFactory;
  final String _debugLabel;
  final Future<void> Function(_DeltaEventLoop eventLoop) _onIdle;
  late final StreamController<DeltaCoreEvent> _controller =
      StreamController<DeltaCoreEvent>.broadcast(onListen: _handleListen);
  late final Stream<DeltaCoreEvent> _stream = Stream<DeltaCoreEvent>.multi(
    _handleStreamListen,
    isBroadcast: true,
  );

  ReceivePort? _eventPort;
  StreamSubscription<dynamic>? _eventSubscription;
  Isolate? _isolate;
  ffi.Pointer<axichat_dc_event_wait_t>? _eventWait;
  bool _started = false;
  bool _stopRequested = false;
  bool _disposed = false;
  bool _controllerClosed = false;
  Future<void>? _startFuture;
  Future<void>? _disposeFuture;
  Completer<void>? _stoppedCompleter;

  Stream<DeltaCoreEvent> get stream => _stream;

  bool get hasListener => _controller.hasListener;

  void requestStop() {
    _requestStop();
  }

  void _handleListen() {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    final startFuture = _startLoop();
    _startFuture = startFuture;
    unawaited(startFuture);
  }

  void _handleStreamListen(MultiStreamController<DeltaCoreEvent> controller) {
    var sourceCompleted = false;
    final subscription = _controller.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: () {
        sourceCompleted = true;
        controller.close();
        unawaited(_disposeIfStillIdle());
      },
    );
    controller
      ..onPause = subscription.pause
      ..onResume = subscription.resume
      ..onCancel = () =>
          _cancelStreamListener(subscription, sourceCompleted: sourceCompleted);
  }

  Future<void> _cancelStreamListener(
    StreamSubscription<DeltaCoreEvent> subscription, {
    required bool sourceCompleted,
  }) async {
    await subscription.cancel();
    if (sourceCompleted) {
      return;
    }
    await _disposeIfStillIdle();
  }

  Future<void> _disposeIfStillIdle() async {
    await Future<void>.delayed(Duration.zero);
    if (_disposed || _controller.hasListener) {
      return;
    }
    await _onIdle(this);
  }

  Future<void> _startLoop() async {
    final emitter = _emitterFactory();
    if (emitter == ffi.nullptr) {
      _controller.addError(
        const DeltaOperationException('Failed to obtain Delta event emitter'),
      );
      unawaited(_closeController());
      return;
    }
    _eventWait = deltaBindings.axichat_dc_event_wait_new(emitter);
    _stoppedCompleter = Completer<void>();
    if (_stopRequested) {
      deltaBindings.axichat_dc_event_wait_cancel(_eventWait!);
    }
    _eventPort = ReceivePort('delta-events($_debugLabel)');
    _eventSubscription = _eventPort!.listen((message) {
      if (message is _DeltaRawEvent) {
        _controller.add(
          DeltaCoreEvent(
            type: message.type,
            data1: message.data1,
            data2: message.data2,
            data1Text: message.data1Text,
            data2Text: message.data2Text,
            accountId: message.accountId == 0 ? null : message.accountId,
          ),
        );
      } else if (message == null) {
        _stoppedCompleter!.complete();
        unawaited(_closeController());
      } else if (message is List) {
        _controller.addError(
          RemoteError(message[0].toString(), message[1].toString()),
        );
      }
    });
    try {
      _isolate = await Isolate.spawn<_EventLoopConfig>(
        _eventLoop,
        _EventLoopConfig(
          waitAddress: _eventWait!.address,
          eventPort: _eventPort!.sendPort,
        ),
        onExit: _eventPort!.sendPort,
        onError: _eventPort!.sendPort,
        errorsAreFatal: true,
        debugName: 'delta-event-loop($_debugLabel)',
      );
    } on IsolateSpawnException catch (error, stackTrace) {
      _controller.addError(error, stackTrace);
      unawaited(_closeController());
    }
  }

  void _requestStop() {
    if (_stopRequested) {
      return;
    }
    _stopRequested = true;
    final eventWait = _eventWait;
    if (eventWait != null) {
      deltaBindings.axichat_dc_event_wait_cancel(eventWait);
    }
  }

  Future<void> dispose() async {
    final activeDispose = _disposeFuture;
    if (activeDispose != null) {
      await activeDispose;
      return;
    }
    _disposeFuture = _dispose();
    await _disposeFuture;
  }

  Future<void> _dispose() async {
    if (_disposed) return;
    _disposed = true;
    _requestStop();
    Object? startError;
    StackTrace? startStackTrace;
    if (_started) {
      try {
        await _startFuture;
      } on Exception catch (error, stackTrace) {
        startError = error;
        startStackTrace = stackTrace;
      }
      if (_isolate != null) {
        await _stoppedCompleter!.future;
      }
    }
    final eventWait = _eventWait;
    _eventWait = null;
    if (eventWait != null) {
      deltaBindings.axichat_dc_event_wait_free(eventWait);
    }
    await _eventSubscription?.cancel();
    _eventPort?.close();
    unawaited(_closeController());
    _isolate = null;
    if (startError != null) {
      Error.throwWithStackTrace(startError, startStackTrace!);
    }
  }

  Future<void> _closeController() {
    if (_controllerClosed) {
      return _controller.done;
    }
    _controllerClosed = true;
    return _controller.close();
  }
}

sealed class DeltaSafeException implements Exception {
  const DeltaSafeException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class DeltaAllocationException extends DeltaSafeException {
  const DeltaAllocationException(super.message);
}

enum DeltaAuthenticationOutcome {
  authenticated,
  connected,
  rejected,
  inconclusive
}

final class DeltaAuthenticationEvidence {
  const DeltaAuthenticationEvidence(
      {required this.session,
      required this.attempt,
      required this.account,
      required this.protocol,
      required this.outcome});
  final int session;
  final int attempt;
  final String account;
  final String protocol;
  final DeltaAuthenticationOutcome outcome;

  static DeltaAuthenticationEvidence? parse(String? source) {
    if (source == null) return null;
    try {
      final value = jsonDecode(source);
      if (value is! Map<String, dynamic> || value['version'] != 1) return null;
      final session = value['session'];
      final attempt = value['attempt'];
      final account = value['account'];
      final protocol = value['protocol'];
      final result = value['outcome'];
      if (session is! int ||
          session <= 0 ||
          attempt is! int ||
          attempt <= 0 ||
          account is! String ||
          account.isEmpty ||
          protocol is! String ||
          !const {'imap', 'smtp', 'configuration'}.contains(protocol)) {
        return null;
      }
      final outcome = DeltaAuthenticationOutcome.values
          .where((item) => item.name == result)
          .firstOrNull;
      if (outcome == null) return null;
      return DeltaAuthenticationEvidence(
          session: session,
          attempt: attempt,
          account: account,
          protocol: protocol,
          outcome: outcome);
    } on FormatException {
      return null;
    }
  }
}

final class DeltaOperationException extends DeltaSafeException {
  const DeltaOperationException(super.message);

  DeltaAuthenticationEvidence? get authenticationEvidence {
    try {
      final value = jsonDecode(message);
      if (value is! Map<String, dynamic>) return null;
      final encoded = value['axichatAuthentication'];
      return encoded is String
          ? DeltaAuthenticationEvidence.parse(encoded)
          : null;
    } on FormatException {
      return null;
    }
  }
}

final class DeltaStateException extends DeltaSafeException {
  const DeltaStateException(super.message);
}

final class DeltaAccountUnavailableException extends DeltaSafeException {
  const DeltaAccountUnavailableException(this.accountId)
      : super('Account $accountId is unavailable');

  final int accountId;
}

final class DeltaConfigurationTimeoutException extends DeltaSafeException {
  const DeltaConfigurationTimeoutException()
      : super('Email configuration timed out');
}

final class DeltaTransportSecurityException extends DeltaSafeException {
  const DeltaTransportSecurityException(super.message);
}

class _DeltaRawEvent {
  const _DeltaRawEvent({
    required this.type,
    required this.data1,
    required this.data2,
    this.data1Text,
    this.data2Text,
    required this.accountId,
  });

  final int type;
  final int data1;
  final int data2;
  final String? data1Text;
  final String? data2Text;
  final int accountId;
}

class _EventLoopConfig {
  const _EventLoopConfig({
    required this.waitAddress,
    required this.eventPort,
  });

  final int waitAddress;
  final SendPort eventPort;
}

void _eventLoop(_EventLoopConfig config) {
  final bindings = DeltaChatBindings(loadDeltaLibrary());
  final eventWait = ffi.Pointer<axichat_dc_event_wait_t>.fromAddress(
    config.waitAddress,
  );
  while (true) {
    final eventPtr = bindings.axichat_dc_event_wait_next(eventWait);
    if (eventPtr == ffi.nullptr) {
      return;
    }
    try {
      final type = bindings.dc_event_get_id(eventPtr);
      final data1 = bindings.dc_event_get_data1_int(eventPtr);
      final data2 = bindings.dc_event_get_data2_int(eventPtr);
      final data1Str = _takeString(
        bindings.dc_event_get_data1_str(eventPtr),
        bindings: bindings,
      );
      final data2Str = _takeString(
        bindings.dc_event_get_data2_str(eventPtr),
        bindings: bindings,
      );
      final accountId = bindings.dc_event_get_account_id(eventPtr);
      config.eventPort.send(
        _DeltaRawEvent(
          type: type,
          data1: data1,
          data2: data2,
          data1Text: data1Str,
          data2Text: data2Str,
          accountId: accountId,
        ),
      );
    } finally {
      bindings.dc_event_unref(eventPtr);
    }
  }
}

ffi.Pointer<ffi.Char> _toCString(String value) =>
    value.toNativeUtf8().cast<ffi.Char>();

T _withSecret<T>(String? value, T Function(ffi.Pointer<ffi.Char>) fn) {
  if (value == null) return fn(ffi.nullptr);
  if (value.contains('\u0000')) {
    throw const DeltaOperationException('Invalid key input');
  }
  final pointer = value.toNativeUtf8();
  final length = pointer.length;
  try {
    return fn(pointer.cast<ffi.Char>());
  } finally {
    pointer.cast<ffi.Uint8>().asTypedList(length).fillRange(0, length, 0);
    malloc.free(pointer);
  }
}

T _withCString<T>(String value, T Function(ffi.Pointer<ffi.Char>) fn) {
  final pointer = value.toNativeUtf8().cast<ffi.Char>();
  try {
    return fn(pointer);
  } finally {
    malloc.free(pointer);
  }
}

String? _takeString(ffi.Pointer<ffi.Char> ptr, {DeltaChatBindings? bindings}) {
  if (ptr == ffi.nullptr) {
    return null;
  }
  final result = ptr.cast<Utf8>().toDartString();
  (bindings ?? deltaBindings).dc_str_unref(ptr);
  return result;
}

String? _cleanString(String? value) =>
    value == null || value.isEmpty ? null : value;

Map<String, Object?> _parseAxichatJsonResult(
  String? jsonValue, {
  required String operation,
  bool allowUnlockFailure = false,
}) {
  if (jsonValue == null || jsonValue.trim().isEmpty) {
    throw DeltaOperationException('Failed to $operation');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonValue);
  } on FormatException catch (error) {
    throw DeltaOperationException(
      'Failed to $operation: invalid native response (${error.message})',
    );
  }
  if (decoded is! Map<String, Object?>) {
    throw DeltaOperationException('Failed to $operation: invalid native shape');
  }
  if (decoded['ok'] == true ||
      (allowUnlockFailure && decoded['reason'] == 'unlock_failed')) {
    return decoded;
  }
  final reason = decoded['reason']?.toString();
  throw DeltaOperationException(
    reason == null || reason.isEmpty
        ? 'Failed to $operation'
        : 'Failed to $operation: $reason',
  );
}

int _jsonInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _nativeContactBlockErrorMessage({
  required String operation,
  required int contactId,
  required Object? message,
}) {
  final details = message?.toString().trim();
  final suffix = details == null || details.isEmpty ? '' : ': $details';
  return 'Failed to $operation $contactId$suffix';
}

void _ensureSuccess(
  int code,
  String operation, [
  String? Function()? errorProvider,
]) {
  if (code == 0) {
    final details = errorProvider?.call();
    final suffix = details == null || details.isEmpty ? '' : ': $details';
    throw DeltaOperationException('Failed to $operation$suffix');
  }
}

void _ensurePositive(
  int value,
  String operation, [
  String? Function()? errorProvider,
]) {
  if (value <= 0) {
    final details = errorProvider?.call();
    final suffix = details == null || details.isEmpty ? '' : ': $details';
    throw DeltaOperationException('Failed to $operation$suffix (code: $value)');
  }
}

void _ensureState(bool predicate, String operation) {
  if (!predicate) {
    throw DeltaStateException('Cannot $operation before opening the context');
  }
}
