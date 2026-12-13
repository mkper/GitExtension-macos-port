import Foundation

@MainActor
struct WorkspaceLayoutStore {
    let defaults: UserDefaults
    var layoutFile: URL?

    var lastRepository: URL? {
        get { defaults.string(forKey: "workspace.lastRepository").map { URL(filePath: $0, directoryHint: .isDirectory) } }
        nonmutating set { defaults.set(newValue?.path, forKey: "workspace.lastRepository") }
    }

    func load(for root: URL) -> WorkspaceLayout {
        let data = if let layoutFile { try? Data(contentsOf: layoutFile) } else { defaults.data(forKey: key(root)) }
        guard let data else { return WorkspaceLayout() }
        return (try? JSONDecoder().decode(WorkspaceLayout.self, from: data)) ?? WorkspaceLayout()
    }

    func save(_ layout: WorkspaceLayout, for root: URL) {
        guard let data = try? JSONEncoder().encode(layout) else { return }
        if let layoutFile {
            try? data.write(to: layoutFile, options: .atomic)
        } else {
            defaults.set(data, forKey: key(root))
        }
    }

    private func key(_ root: URL) -> String { "workspace.layout." + root.standardizedFileURL.path }
}
