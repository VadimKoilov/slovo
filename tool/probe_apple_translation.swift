// Проба системного локального перевода (macOS 26+, Translation framework).
// Запуск: swift tool/probe_apple_translation.swift
// ignore-for-tooling: dev script
import Foundation
import Translation

guard #available(macOS 26.0, *) else {
    print("нужна macOS 26+"); exit(1)
}

func translate(_ text: String, from: String, to: String) async throws -> String {
    let session = TranslationSession(
        installedSource: Locale.Language(identifier: from),
        target: Locale.Language(identifier: to))
    let response = try await session.translate(text)
    return response.targetText
}

let availability = await LanguageAvailability().status(
    from: Locale.Language(identifier: "en"),
    to: Locale.Language(identifier: "ru"))
print("доступность en→ru: \(availability)")

do {
    print("en→ru:", try await translate("let you in", from: "en", to: "ru"))
    print("ru→en:", try await translate("чем скорее, тем лучше", from: "ru", to: "en"))
} catch {
    print("ошибка: \(error.localizedDescription)")
}
