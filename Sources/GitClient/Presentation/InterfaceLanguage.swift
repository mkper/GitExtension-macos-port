import Foundation
import GitCore

enum InterfaceLanguage: String, CaseIterable {
    case russian = "ru"
    case english = "en"

    init(locale: Locale) {
        self = Self(rawValue: locale.language.languageCode?.identifier ?? "") ?? .russian
    }

    var locale: Locale { Locale(identifier: rawValue) }

    private static let localizedBundles: [Self: Bundle] = {
        var bundles = [Bundle.main]
        #if SWIFT_PACKAGE
        if Bundle.main.path(forResource: Self.russian.rawValue, ofType: "lproj") == nil {
            bundles.append(.module)
        }
        #endif
        return Dictionary(uniqueKeysWithValues: allCases.compactMap { language in
            let result = bundles.lazy.compactMap {
                $0.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
            }.first
            return result.map { (language, $0) }
        })
    }()

    private var bundle: Bundle { Self.localizedBundles[self] ?? .main }

    static func translate(_ key: String, locale: Locale) -> String {
        Self(locale: locale).text(key)
    }

    func text(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: arguments)
    }

    func checkState(_ state: String) -> String {
        let key = "commitCheck.state." + state
        return bundle.localizedString(forKey: key, value: state, table: nil)
    }

    func message(_ error: any Error) -> String {
        if let gitError = error as? GitError { return text(gitError.localized(in: bundle, locale: locale)) }
        return error.localizedDescription
    }
}
