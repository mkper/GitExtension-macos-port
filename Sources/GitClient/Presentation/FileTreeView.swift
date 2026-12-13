import Charts
import GitCore
import SwiftUI

struct FileTreeView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let repository: any RepositoryAccess
    let revision: String
    let open: (String) -> Void
    @State private var paths: [String] = []
    @State private var query = ""
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            TextField("Найти файл", text: $query).textFieldStyle(.roundedBorder).padding(8)
            if let failure {
                ContentUnavailableView("Ошибка чтения дерева", systemImage: "exclamationmark.triangle", description: Text(failure))
            } else {
                let filtered = query.isEmpty ? paths : paths.filter { $0.localizedStandardContains(query) }
                List {
                    OutlineGroup(TreeNode.nodes(filtered), children: \.children) { node in
                        if node.children == nil {
                            Button { open(node.path) } label: { Label(node.name, systemImage: "doc") }
                                .buttonStyle(.plain)
                                .help(node.path)
                        } else {
                            Label(node.name, systemImage: "folder")
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .task(id: revision) {
            do {
                let text = try await repository.commands.text(["ls-tree", "-r", "--name-only", "-z", revision, "--"])
                if !Task.isCancelled { paths = text.split(separator: "\0").map(String.init); failure = nil }
            } catch { if !Task.isCancelled { failure = language.message(error) } }
        }
    }
}

#if DEBUG
#Preview {
    FileTreeView(repository: PreviewFixtures.repository, revision: PreviewRepository.commit.id) { _ in }.frame(width: 550, height: 390)
}
#endif
