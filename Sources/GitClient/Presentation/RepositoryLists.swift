import GitCore
import SwiftUI

struct RepositoryLists: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    @State private var submodules = ""
    @State private var query = ""

    var body: some View {
        Group {
            switch workspace.page {
            case .stashes: stashes
            case .remotes: remotes
            case .worktrees: worktrees
            case .submodules: modules
            default: references
            }
        }
        .task(id: [String(describing: workspace.page), String(workspace.statusRevision)]) {
            guard workspace.page == .submodules, let repository = workspace.repository else { return }
            submodules = ""
            do {
                let output = try await repository.commands.text(["submodule", "status", "--recursive"])
                if !Task.isCancelled { submodules = output }
            } catch { if !Task.isCancelled { submodules = language.message(error) } }
        }
    }

    private var stashes: some View {
        makeList(items: workspace.status?.stashes ?? [], emptyTitle: "Нет отложений", icon: "archivebox") { stash in
            itemRow("archivebox", title: stash.subject, detail: stash.id + "   " + stash.object.prefix(8)) {
                Button("Показать") {
                    workspace.showResult("Содержимое отложения", ["stash", "show", "--patch", "--include-untracked", stash.id])
                }
                Menu("Действия") {
                    Button("Применить") { workspace.run("Применение отложения", ["stash", "apply", "--index", stash.id]) }
                    Button("Применить и убрать") { workspace.run("Применение отложения", ["stash", "pop", "--index", stash.id]) }
                    Button("Создать ветку…") {
                        workspace.prompt = Prompt("Ветка из отложения", stash.subject, label: "Создать",
                                                  fields: [.init("branch", "Имя ветки")]) { fields in
                            if let branch = fields["branch"] { workspace.run("Ветка из отложения", ["stash", "branch", branch, stash.id]) }
                        }
                    }
                    Button("Удалить…", role: .destructive) {
                        workspace.confirm("Удалить отложение", detail: stash.subject, args: ["stash", "drop", stash.id])
                    }
                }
            }
        } header: {
            Button("Отложить изменения…") { workspace.stash() }.buttonStyle(.borderedProminent)
                .disabled(workspace.status?.isBare == true)
        }
    }

    private var remotes: some View {
        makeList(items: workspace.status?.remotes ?? [], emptyTitle: "Нет удалённых репозиториев", icon: "network") { remote in
            itemRow("network", title: remote.name, detail: remote.fetchURL == remote.pushURL
                    ? remote.fetchURL : "Fetch  " + remote.fetchURL + "\nPush   " + remote.pushURL) {
                Button("Fetch") { workspace.run("Fetch", ["fetch", "--prune", "--", remote.name]) }
                Menu("Действия") {
                    Button("Создать локальные ветки…") { workspace.trackingBranches(remote: remote) }
                    Button("Изменить адрес Fetch…") { workspace.editRemote(remote, push: false) }
                    Button("Изменить адрес Push…") { workspace.editRemote(remote, push: true) }
                    Button("Переименовать…") {
                        workspace.prompt = Prompt("Переименовать remote", remote.name, label: "Сохранить",
                                                  fields: [.init("name", "Новое имя", value: remote.name)]) { fields in
                            if let name = fields["name"] {
                                workspace.run("Переименование remote", ["remote", "rename", "--", remote.name, name])
                            }
                        }
                    }
                    Button("Удалить…", role: .destructive) {
                        workspace.confirm("Удалить remote", detail: remote.name, args: ["remote", "remove", "--", remote.name])
                    }
                }
            }
        } header: {
            Button("Добавить remote…") { workspace.addRemote() }.buttonStyle(.borderedProminent)
        }
    }

    private var worktrees: some View {
        makeList(items: workspace.status?.worktrees ?? [], emptyTitle: "Нет рабочих деревьев", icon: "rectangle.stack") { tree in
            let active = tree.path == workspace.repository?.root.path
            let branch = tree.isBare ? "Bare" : tree.branch.isEmpty ? String(tree.revision.prefix(8)) :
                tree.branch.replacingOccurrences(of: "refs/heads/", with: "")
            itemRow(tree.locked ? "lock" : "folder", title: branch, detail: tree.path) {
                if active { Text("Открыто").font(.caption).foregroundStyle(.secondary) }
                else { Button("Открыть") { workspace.open(URL(filePath: tree.path)) } }
                if !tree.isBare && tree != workspace.status?.worktrees.first {
                    Menu("Действия") {
                        Button(LocalizedStringKey(tree.locked ? "Разблокировать" : "Заблокировать")) {
                            workspace.run("Рабочее дерево", ["worktree", tree.locked ? "unlock" : "lock", "--", tree.path])
                        }
                        Button("Удалить…", role: .destructive) {
                            workspace.confirm("Удалить рабочее дерево", detail: tree.path,
                                              args: ["worktree", "remove", "--", tree.path])
                        }
                        .disabled(active)
                    }
                }
            }
        } header: {
            Button("Добавить дерево…") { workspace.addWorktree() }.buttonStyle(.borderedProminent)
        }
    }

    private var modules: some View {
        VStack(spacing: 0) {
            listHeader {
                Button("Синхронизировать") { workspace.run("Синхронизация подмодулей", ["submodule", "sync", "--recursive"]) }
                Button("Обновить") { workspace.run("Обновление подмодулей", ["submodule", "update", "--init", "--recursive"]) }
                Button("Добавить подмодуль…") { workspace.addSubmodule() }.buttonStyle(.borderedProminent)
                let builders = workspace.localTools.filter(\.availableForSubmodules)
                if !builders.isEmpty {
                    Menu("Обновить и собрать") {
                        ForEach(builders) { tool in Button(tool.title) { workspace.updateAndBuild(tool) } }
                    }
                }
            }
            if submodules.isEmpty {
                ContentUnavailableView("Нет подмодулей", systemImage: "shippingbox")
            } else {
                PlainCode(text: submodules)
            }
        }
    }

    private var references: some View {
        let items = (workspace.status?.references ?? []).filter { query.isEmpty || $0.name.localizedStandardContains(query) }
        return makeList(items: items, emptyTitle: "Ветки и теги не найдены", icon: "arrow.triangle.branch") { reference in
            itemRow(reference.isTag ? "tag" : reference.isRemote ? "network" : "arrow.triangle.branch",
                    title: reference.name, detail: [String(reference.object.prefix(8)), reference.upstream, reference.tracking]
                        .compactMap(\.nonEmpty).joined(separator: "   ·   ")) {
                if reference.isCurrent { Text("Текущая").font(.caption).foregroundStyle(.secondary) }
                Button("История") { workspace.select(.reference(reference.id)) }
                Menu("Действия") { ReferenceMenu(workspace: workspace, reference: reference) }
            }
            .contextMenu { ReferenceMenu(workspace: workspace, reference: reference) }
        } header: {
            TextField("Фильтр по имени", text: $query).textFieldStyle(.roundedBorder).frame(width: 230)
            Button("Новая ветка…") { workspace.newBranch() }
            Button("Новый тег…") { workspace.tag() }.buttonStyle(.borderedProminent)
            Button("Слитые ветки…") { workspace.mergedBranches() }.disabled(workspace.status?.hasHead != true)
        }
    }

    private func makeList<Item: Identifiable, Row: View, Header: View>(
        items: [Item], emptyTitle: LocalizedStringKey, icon: String, @ViewBuilder row: @escaping (Item) -> Row,
        @ViewBuilder header: () -> Header
    ) -> some View {
        VStack(spacing: 0) {
            listHeader(header)
            if items.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: icon)
            } else {
                List(items) { item in row(item).padding(.vertical, 5) }
                    .listStyle(.plain)
            }
        }
    }

    private func listHeader<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                content()
            }
            .disabled(workspace.busy != nil)
            .padding(.horizontal, 16)
            .frame(height: 45)
            Divider()
        }
    }

    private func itemRow<Actions: View>(_ symbol: String, title: String, detail: String,
                                       @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer()
            actions().disabled(workspace.busy != nil)
        }
    }
}

#if DEBUG
#Preview {
    RepositoryLists(workspace: PreviewFixtures.workspace(page: .references)).frame(width: 690, height: 490)
}
#endif
