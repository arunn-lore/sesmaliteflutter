package com.shantiniketan.teacher.sesmalite_flutter

import android.util.Base64
import extras.CryptoUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import javax.crypto.Cipher
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sesmalite/chat_crypto")
            .setMethodCallHandler { call, result ->
                val text = call.argument<String>("text")
                if (text == null) {
                    result.error("INVALID_CHAT_TEXT", "Chat text is required.", null)
                    return@setMethodCallHandler
                }

                val encrypt = when (call.method) {
                    "encrypt" -> true
                    "decrypt" -> false
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }

                try {
                    val key = Base64.decode(CryptoUtils.getGlobalKeyBase64(), Base64.NO_WRAP)
                    val cipher = Cipher.getInstance("AES/ECB/PKCS5Padding")
                    cipher.init(
                        if (encrypt) Cipher.ENCRYPT_MODE else Cipher.DECRYPT_MODE,
                        SecretKeySpec(key, "AES")
                    )
                    val output = if (encrypt) {
                        Base64.encodeToString(
                            cipher.doFinal(text.toByteArray(Charsets.UTF_8)),
                            Base64.NO_WRAP
                        )
                    } else {
                        String(
                            cipher.doFinal(Base64.decode(text, Base64.NO_WRAP)),
                            Charsets.UTF_8
                        )
                    }
                    result.success(output)
                } catch (_: Exception) {
                    result.error(
                        "CHAT_CRYPTO_FAILED",
                        "Could not process this chat message.",
                        null
                    )
                }
            }
    }
}
