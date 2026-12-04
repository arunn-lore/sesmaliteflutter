import 'package:flutter/services.dart';

abstract interface class ChatMessageCipher {
  Future<String> encrypt(String text);

  Future<String> decrypt(String text);
}

class PlatformChatMessageCipher implements ChatMessageCipher {
  const PlatformChatMessageCipher();

  static const _channel = MethodChannel('sesmalite/chat_crypto');

  @override
  Future<String> encrypt(String text) => _transform('encrypt', text);

  @override
  Future<String> decrypt(String text) => _transform('decrypt', text);

  Future<String> _transform(String method, String text) async {
    final result = await _channel.invokeMethod<String>(method, {'text': text});
    if (result == null) {
      throw PlatformException(
        code: 'CHAT_CRYPTO_EMPTY_RESULT',
        message: 'Could not process this chat message.',
      );
    }
    return result;
  }
}
