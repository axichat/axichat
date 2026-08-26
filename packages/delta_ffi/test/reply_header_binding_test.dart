import 'dart:ffi';

import 'package:delta_ffi/delta_safe.dart';
import 'package:delta_ffi/src/bindings.dart';
import 'package:ffi/ffi.dart';
import 'package:test/test.dart';

String? _replyToRfc724Mid;
bool _acceptReplyToRfc724Mid = true;
var _sendCount = 0;

Pointer<dc_context_t> _dcContextNewClosed(Pointer<Char> databasePath) =>
    Pointer<dc_context_t>.fromAddress(1);

int _dcContextOpen(
  Pointer<dc_context_t> context,
  Pointer<Char> passphrase,
) =>
    1;

void _dcContextUnref(Pointer<dc_context_t> context) {}

Pointer<dc_msg_t> _dcMsgNew(Pointer<dc_context_t> context, int viewType) =>
    Pointer<dc_msg_t>.fromAddress(2);

void _dcMsgSetText(Pointer<dc_msg_t> message, Pointer<Char> text) {}

int _dcMsgSetReplyToRfc724Mid(
  Pointer<dc_msg_t> message,
  Pointer<Char> rfc724Mid,
) {
  _replyToRfc724Mid = rfc724Mid.cast<Utf8>().toDartString();
  return _acceptReplyToRfc724Mid ? 1 : 0;
}

int _dcSendMsg(
  Pointer<dc_context_t> context,
  int chatId,
  Pointer<dc_msg_t> message,
) {
  _sendCount += 1;
  return 73;
}

void _dcMsgUnref(Pointer<dc_msg_t> message) {}

DeltaChatBindings _replyHeaderBindings() => DeltaChatBindings.fromLookup(
      <T extends NativeType>(symbolName) {
        return switch (symbolName) {
          'dc_context_new_closed' =>
            Pointer.fromFunction<Pointer<dc_context_t> Function(Pointer<Char>)>(
                    _dcContextNewClosed)
                .cast<T>(),
          'dc_context_open' => Pointer.fromFunction<
                  Int32 Function(
                      Pointer<dc_context_t>, Pointer<Char>)>(_dcContextOpen, 0)
              .cast<T>(),
          'dc_context_unref' =>
            Pointer.fromFunction<Void Function(Pointer<dc_context_t>)>(
              _dcContextUnref,
            ).cast<T>(),
          'dc_msg_new' => Pointer.fromFunction<
                  Pointer<dc_msg_t> Function(
                      Pointer<dc_context_t>, Int32)>(_dcMsgNew)
              .cast<T>(),
          'dc_msg_set_text' => Pointer.fromFunction<
                  Void Function(
                      Pointer<dc_msg_t>, Pointer<Char>)>(_dcMsgSetText)
              .cast<T>(),
          'dc_msg_set_reply_to_rfc724_mid' => Pointer.fromFunction<
                      Int Function(Pointer<dc_msg_t>, Pointer<Char>)>(
                  _dcMsgSetReplyToRfc724Mid, 0)
              .cast<T>(),
          'dc_send_msg' => Pointer.fromFunction<
                  Uint32 Function(Pointer<dc_context_t>, Uint32,
                      Pointer<dc_msg_t>)>(_dcSendMsg, 0)
              .cast<T>(),
          'dc_msg_unref' =>
            Pointer.fromFunction<Void Function(Pointer<dc_msg_t>)>(
              _dcMsgUnref,
            ).cast<T>(),
          _ => throw StateError('Unexpected Delta symbol: $symbolName'),
        };
      },
    );

Future<DeltaContextHandle> _openContext() async {
  final context = await DeltaSafe(
    bindings: _replyHeaderBindings(),
  ).createContext(databasePath: 'unused-test-database');
  await context.open(passphrase: 'unused-test-passphrase');
  return context;
}

void main() {
  setUp(() {
    _replyToRfc724Mid = null;
    _acceptReplyToRfc724Mid = true;
    _sendCount = 0;
  });

  test('text send passes the exact RFC Message-ID to Delta Core', () async {
    final context = await _openContext();
    addTearDown(context.close);

    final messageId = await context.sendText(
      chatId: 41,
      message: 'Reply',
      replyToRfc724Mid: 'CaseSensitive.Local@example.net',
    );

    expect(messageId, 73);
    expect(_replyToRfc724Mid, 'CaseSensitive.Local@example.net');
    expect(_sendCount, 1);
  });

  test('Core rejection prevents a message with an invalid reply id', () async {
    final context = await _openContext();
    addTearDown(context.close);
    _acceptReplyToRfc724Mid = false;

    await expectLater(
      context.sendText(
        chatId: 41,
        message: 'Reply',
        replyToRfc724Mid: 'device-local-message-id',
      ),
      throwsA(isA<DeltaOperationException>()),
    );

    expect(_replyToRfc724Mid, 'device-local-message-id');
    expect(_sendCount, 0);
  });
}
