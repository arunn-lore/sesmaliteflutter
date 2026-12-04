import CommonCrypto
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "SesmaliteChatCrypto"
    ) else {
      assertionFailure("Could not register the Sesmalite chat crypto channel.")
      return
    }
    let channel = FlutterMethodChannel(
      name: "sesmalite/chat_crypto",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard let text = (call.arguments as? [String: Any])?["text"] as? String else {
        result(FlutterError(
          code: "INVALID_CHAT_TEXT",
          message: "Chat text is required.",
          details: nil
        ))
        return
      }

      let encrypt: Bool
      switch call.method {
      case "encrypt":
        encrypt = true
      case "decrypt":
        encrypt = false
      default:
        result(FlutterMethodNotImplemented)
        return
      }

      do {
        result(try self.transformChatText(text, encrypt: encrypt))
      } catch {
        result(FlutterError(
          code: "CHAT_CRYPTO_FAILED",
          message: "Could not process this chat message.",
          details: nil
        ))
      }
    }
  }

  private func transformChatText(_ text: String, encrypt: Bool) throws -> String {
    guard
      let keyURL = Bundle.main.url(forResource: "ChatCryptoKey", withExtension: "plist"),
      let properties = try PropertyListSerialization.propertyList(
        from: Data(contentsOf: keyURL),
        options: [],
        format: nil
      ) as? [String: String],
      let encodedKey = properties["GlobalKey"],
      let key = Data(base64Encoded: encodedKey),
      [16, 24, 32].contains(key.count)
    else {
      throw NSError(domain: "SesmaliteChatCrypto", code: 1)
    }

    let input: Data
    if encrypt {
      input = Data(text.utf8)
    } else {
      guard let decoded = Data(base64Encoded: text) else {
        throw NSError(domain: "SesmaliteChatCrypto", code: 2)
      }
      input = decoded
    }

    var output = Data(count: input.count + kCCBlockSizeAES128)
    var outputLength: size_t = 0
    let status: CCCryptorStatus = output.withUnsafeMutableBytes {
      (outputBuffer: UnsafeMutableRawBufferPointer) in
      input.withUnsafeBytes { (inputBuffer: UnsafeRawBufferPointer) in
        key.withUnsafeBytes { (keyBuffer: UnsafeRawBufferPointer) in
          CCCrypt(
            encrypt ? CCOperation(kCCEncrypt) : CCOperation(kCCDecrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode),
            keyBuffer.baseAddress,
            size_t(key.count),
            nil,
            inputBuffer.baseAddress,
            size_t(input.count),
            outputBuffer.baseAddress,
            size_t(output.count),
            &outputLength
          )
        }
      }
    }
    guard status == kCCSuccess else {
      throw NSError(domain: "SesmaliteChatCrypto", code: Int(status))
    }

    output.removeSubrange(Int(outputLength)..<output.count)
    if encrypt {
      return output.base64EncodedString()
    }
    guard let decrypted = String(data: output, encoding: .utf8) else {
      throw NSError(domain: "SesmaliteChatCrypto", code: 3)
    }
    return decrypted
  }
}
