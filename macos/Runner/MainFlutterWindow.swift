import Cocoa
import FlutterMacOS
import Translation

class MainFlutterWindow: NSWindow {
  /// Сессии системного переводчика, по одной на направление (en→ru и т.д.).
  private var translationSessions: [String: TranslationSession] = [:]

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.title = "Слово"
    self.minSize = NSSize(width: 420, height: 560)
    self.contentMinSize = NSSize(width: 420, height: 560)

    setupLocalTranslateChannel(flutterViewController.engine.binaryMessenger)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  /// Локальный перевод через системный Translation framework.
  /// Программный TranslationSession доступен с macOS 26 (без SwiftUI).
  private func setupLocalTranslateChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "dev.slovo/local_translate",
      binaryMessenger: messenger)

    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "translate",
            let args = call.arguments as? [String: Any],
            let text = args["text"] as? String,
            let from = args["from"] as? String,
            let to = args["to"] as? String else {
        result(FlutterError(code: "bad_args", message: "Неверные аргументы", details: nil))
        return
      }
      guard #available(macOS 26.0, *) else {
        result(FlutterError(
          code: "unsupported_os",
          message: "Локальный перевод требует macOS 26 или новее",
          details: nil))
        return
      }
      Task { @MainActor [weak self] in
        guard let self else {
          result(FlutterError(code: "shutdown", message: nil, details: nil))
          return
        }
        do {
          let session = self.session(from: from, to: to)
          let response = try await session.translate(text)
          result(response.targetText)
        } catch {
          result(FlutterError(
            code: "translate_error",
            message: error.localizedDescription,
            details: nil))
        }
      }
    }
  }

  @available(macOS 26.0, *)
  private func session(from: String, to: String) -> TranslationSession {
    let key = "\(from)→\(to)"
    if let cached = translationSessions[key] {
      return cached
    }
    let created = TranslationSession(
      installedSource: Locale.Language(identifier: from),
      target: Locale.Language(identifier: to))
    translationSessions[key] = created
    return created
  }
}
