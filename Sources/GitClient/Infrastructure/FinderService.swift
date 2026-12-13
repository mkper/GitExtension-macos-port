import AppKit
import Observation

@MainActor
final class FinderService: NSObject {
    static let shared = FinderService()

    func register() {
        if NSApplication.shared.servicesProvider as? FinderService !== self {
            NSApplication.shared.servicesProvider = self
        }
    }

    @objc(openGitRepository:userData:error:)
    func openGitRepository(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let localURLs = [NSPasteboard.ReadingOptionKey.urlReadingFileURLsOnly: true]
        let modern = pasteboard.readObjects(forClasses: [NSURL.self], options: localURLs)?.first as? URL
        let legacy = (pasteboard.propertyList(forType: .init("NSFilenamesPboardType")) as? [String])?.first
        guard let url = modern ?? legacy.map({ URL(filePath: $0) }), url.isFileURL else {
            let language = InterfaceLanguage(locale: Locale(identifier: Locale.preferredLanguages.first ?? "ru"))
            error.pointee = language.text("Выберите локальную папку Git.") as NSString
            return
        }
        let directory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            ? url : url.deletingLastPathComponent()
        NSApplication.shared.activate()
        FinderRequests.shared.directory = directory
    }
}
