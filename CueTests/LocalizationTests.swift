import Foundation
import Testing

@Suite("French translation")
struct LocalizationTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization]? }
        struct Localization: Decodable { let stringUnit: StringUnit? }
        struct StringUnit: Decodable { let state: String; let value: String }

        let strings: [String: Entry]
    }

    private static let catalogFiles = ["Cue/Resources", "GameSession/Resources"]

    private static func strings() throws -> [(key: String, entry: Catalog.Entry)] {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try catalogFiles.flatMap { folder in
            let file = root.appending(path: "\(folder)/Localizable.xcstrings")
            return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file)).strings.map { ($0.key, $0.value) }
        }
    }

    private static func placeholders(in text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld)/).map { String($0.output.1) }.sorted()
    }

    @Test func everyStringIsTranslated() throws {
        for (key, entry) in try Self.strings() {
            let french = entry.localizations?["fr"]?.stringUnit
            #expect(french?.state == "translated", "no French translation for \(key)")
        }
    }

    @Test func everyTranslationKeepsThePlaceholdersOfItsKey() throws {
        for (key, entry) in try Self.strings() {
            guard let french = entry.localizations?["fr"]?.stringUnit?.value else { continue }
            #expect(Self.placeholders(in: key) == Self.placeholders(in: french), "\(key)")
        }
    }

    @Test func translationsContainNoEmDash() throws {
        for (key, entry) in try Self.strings() {
            let french = entry.localizations?["fr"]?.stringUnit?.value ?? ""
            #expect(!key.contains("\u{2014}") && !french.contains("\u{2014}"), "\(key)")
        }
    }
}
