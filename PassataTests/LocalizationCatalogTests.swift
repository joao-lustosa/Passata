import Foundation
import Testing
@testable import Passata

private let supportedLanguages = ["pt-BR", "es", "fr", "de", "it", "ja", "zh-Hans"]

@Test
func appAndWidgetBundlesContainTheirLocalizedStrings() throws {
    let testBundle = Bundle(for: LocalizationCatalogTestBundleMarker.self)
    let sourceKeysURL = try #require(testBundle.url(forResource: "LocalizationSourceKeys", withExtension: "json"))
    let sourceKeys = try JSONDecoder().decode(LocalizationSourceKeys.self, from: Data(contentsOf: sourceKeysURL))
    let appBundle = try #require(Bundle(identifier: "app.passata.Passata"))
    #if os(iOS)
    let plugInsURL = try #require(appBundle.builtInPlugInsURL)
    let widgetBundle = try #require(Bundle(url: plugInsURL.appendingPathComponent("PassataWidgetExtension.appex")))
    #endif

    for language in supportedLanguages {
        let appStrings = try localizedStrings(in: appBundle, language: language)
        #expect(appStrings.values.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        for key in sourceKeys.appKeys {
            #expect(appStrings[key] != nil, "Missing app translation for '\(key)' in \(language).")
        }
        #expect(appStrings["Passata"] == "Passata", "The product name must stay unchanged in \(language).")
        #if os(iOS)
        let widgetStrings = try localizedStrings(in: widgetBundle, language: language)
        #expect(widgetStrings.values.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        for key in sourceKeys.widgetKeys {
            #expect(widgetStrings[key] != nil, "Missing widget translation for '\(key)' in \(language).")
        }
        #endif
    }
}

@Test
func germanSessionCountCatalogUsesSingularAndPluralWording() throws {
    let appBundle = try #require(Bundle(identifier: "app.passata.Passata"))
    let values = try localizedStrings(in: appBundle, language: "de")
    #expect(values["{count} session"] == "{count} Sitzung")
    #expect(values["{count} sessions"] == "{count} Sitzungen")
}

@Test
func simplifiedChineseCycleNotificationsUseTheExistingCycleTerm() throws {
    let appBundle = try #require(Bundle(identifier: "app.passata.Passata"))
    let values = try localizedStrings(in: appBundle, language: "zh-Hans")

    #expect(values["Cycle complete"] == "循环已完成")
    #expect(values["End of cycle"] == "循环结束")
    #expect(values["Your cycle is complete. Take a moment before starting again."] ==
            "本轮循环已完成。重新开始前请稍作休息。")
}

private func localizedStrings(in bundle: Bundle, language: String) throws -> [String: String] {
    let fileURL = try #require(
        bundle.url(forResource: "Localizable", withExtension: "strings", subdirectory: "\(language).lproj"),
        "Missing compiled Localizable.strings for \(language) in \(bundle.bundleURL.path)."
    )
    let data = try Data(contentsOf: fileURL)
    let propertyList = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    return try #require(propertyList as? [String: String])
}

private struct LocalizationSourceKeys: Decodable {
    let appKeys: [String]
    let widgetKeys: [String]
}

private final class LocalizationCatalogTestBundleMarker: NSObject {}
