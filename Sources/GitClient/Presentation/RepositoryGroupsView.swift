import Foundation
import SwiftUI

struct RepositoryGroupsView: View {
    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    @State private var groups: [RepositoryGroup]
    @State private var selected: UUID?
    @State private var title = ""
    @State private var source: String?

    init(workspace: Workspace) {
        self.workspace = workspace
        _groups = State(initialValue: workspace.repositoryGroups)
        _selected = State(initialValue: workspace.repositoryGroups.first?.id)
    }

    private var index: Int? { groups.firstIndex { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Категории репозиториев").font(.title2.bold())
            HSplitView {
                VStack(alignment: .leading) {
                    List(groups, selection: $selected) { group in
                        Label(group.title, systemImage: "folder").tag(group.id)
                    }
                    HStack {
                        TextField("Новая категория", text: $title)
                        Button { create() } label: { Image(systemName: "plus") }
                            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .help("Создать категорию")
                    }
                    .padding(8)
                }
                .frame(minWidth: 180, idealWidth: 215, maxWidth: 260)
                if let index {
                    VStack(alignment: .leading) {
                        HStack {
                            TextField("Название категории", text: $groups[index].title)
                            Button("Удалить категорию", role: .destructive) {
                                groups.remove(at: index)
                                selected = groups.first?.id
                            }
                        }
                        .padding(.horizontal, 8)
                        List(groups[index].paths, id: \.self, selection: $source) { path in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(URL(filePath: path).lastPathComponent)
                                Text(path).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            .tag(path)
                        }
                        HStack {
                            Menu("Добавить репозиторий") {
                                Button("Выбрать папку…") {
                                    if let folder = workspace.pickDirectory("Добавить в категорию", button: "Добавить") {
                                        add(folder.path, to: index)
                                    }
                                }
                                ForEach(workspace.recent, id: \.self) { path in
                                    Button(URL(filePath: path).lastPathComponent) { add(path, to: index) }.help(path)
                                }
                            }
                            Button("Убрать из категории") {
                                groups[index].paths.removeAll { $0 == source }
                                source = nil
                            }
                            .disabled(source == nil)
                        }
                        .padding(8)
                    }
                    .frame(minWidth: 345)
                } else {
                    ContentUnavailableView("Создайте категорию", systemImage: "folder.badge.plus")
                }
            }
            .frame(height: 300)
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Сохранить") {
                    workspace.repositoryGroups = groups
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                .disabled(groups.contains { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
        .padding(22).frame(width: 660)
        .onChange(of: selected) { source = nil }
    }

    private func create() {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        let group = RepositoryGroup(title: value)
        groups.append(group)
        selected = group.id
        title = ""
    }

    private func add(_ path: String, to index: Int) {
        guard !groups[index].paths.contains(path) else { return }
        groups[index].paths.append(path)
        source = path
    }
}

#if DEBUG
#Preview {
    RepositoryGroupsView(workspace: PreviewFixtures.workspace())
}
#endif
