import Foundation

// Run from the project root after Xcode has emitted SwiftUI localization keys.
let root = URL(filePath: FileManager.default.currentDirectoryPath)
let resources = root.appending(path: "Sources/GitClient/Resources")
var issues = [String]()
func read(_ language: String, _ table: String) throws -> [String: String] {
    let url = resources.appending(path: "\(language).lproj/\(table).strings")
    return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url))
}

func formats(_ value: String) -> [String] {
    value.matches(of: /%(?:\d+\$)?[-+0 #]*\d*(?:\.\d+)?(?:ll|l|z)?[@diufgs%]/)
        .map { String($0.output) }
}

for table in ["Localizable", "InfoPlist", "ServicesMenu"] {
    let ru = try read("ru", table)
    let en = try read("en", table)
    for key in Set(ru.keys).union(en.keys).sorted() {
        guard let russian = ru[key], let english = en[key], !russian.isEmpty, !english.isEmpty else {
            issues.append("\(table) missing translation: \(key)")
            continue
        }
        if formats(russian) != formats(english) || formats(key) != formats(russian) {
            issues.append("\(table) format mismatch: \(key)")
        }
        if english.contains(/[А-Яа-яЁё]/) || (key.hasPrefix("commitCheck.state.") && [english, russian].contains(key)) {
            issues.append("\(table) untranslated: \(key)")
        }
    }
    print("\(table): ru \(ru.count), en \(en.count)")
}

struct Extraction: Decodable {
    struct Entry: Decodable { let key: String }
    let tables: [String: [Entry]]
}

let build = root.appending(path: ".tmp/ui-build/Build/Intermediates.noindex/GitClient.build/Debug/GitClient.build")
var extracted = Set<String>()
if let files = FileManager.default.enumerator(at: build, includingPropertiesForKeys: nil) {
    for case let file as URL in files where file.pathExtension == "stringsdata" {
        let data = try JSONDecoder().decode(Extraction.self, from: Data(contentsOf: file))
        extracted.formUnion((data.tables["Localizable"] ?? []).map(\.key))
    }
}
if extracted.isEmpty { issues.append("Missing SwiftUI keys. Run ./Scripts/test-ui.sh first.") }
let translations = try read("en", "Localizable")
for key in extracted.subtracting(translations.keys).sorted() {
    issues.append("Missing SwiftUI key: \(key)")
}
print("SwiftUI: \(extracted.count)")
if !issues.isEmpty {
    print(issues.joined(separator: "\n"))
    exit(1)
}
