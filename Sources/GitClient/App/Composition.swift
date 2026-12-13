import Foundation
import GitCore

@MainActor
enum Composition {
    static func workspaceDependencies(defaults: UserDefaults = .standard) -> WorkspaceDependencies {
        WorkspaceDependencies(openRepository: { url, executable in
            try await Repository.open(url, executable: executable)
        }, git: { url, executable in
            Git(directory: url, executable: executable)
        }, watcher: FileSystemWatcher(), ignoreEntries: { urls, root in
            try await ignoreFile.entries(for: urls, in: root)
        }, writeIgnoreRules: { rules, destination, directory in
            switch destination {
            case .repository: try await ignoreFile.add(rules, in: directory)
            case .local: try await ignoreFile.addLocal(rules, in: directory)
            }
        }, defaults: defaults, desktop: .macOS)
    }

    private static let ignoreFile = IgnoreFileStore()
}
