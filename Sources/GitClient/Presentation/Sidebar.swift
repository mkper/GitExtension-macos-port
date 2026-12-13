import GitCore
import SwiftUI
import UniformTypeIdentifiers

struct Sidebar: View {
    let workspace: Workspace
    @Environment(\.locale) private var locale

    var body: some View {
        List(selection: Binding(get: { workspace.page }, set: { if let page = $0 { workspace.select(page) } })) {
            Section("Репозиторий") {
                row(.history)
                if workspace.status?.isBare != true {
                    row(.working, badge: workspace.status?.changes.count)
                }
                row(.reflog)
                row(.stashes, badge: workspace.status?.stashes.count)
            }
            Section("Ссылки") {
                row(.references)
                DisclosureGroup(isExpanded: disclosure("local", initiallyExpanded: true)) {
                    ForEach(workspace.status?.references.filter(\.isLocal) ?? []) { reference in
                        referenceRow(reference)
                    }
                } label: { Label("Локальные ветки", systemImage: "arrow.triangle.branch") }
                DisclosureGroup(isExpanded: disclosure("remote")) {
                    ForEach(workspace.status?.references.filter(\.isRemote) ?? []) { reference in
                        referenceRow(reference)
                    }
                } label: { Label("Удалённые ветки", systemImage: "point.3.filled.connected.trianglepath.dotted") }
                DisclosureGroup(isExpanded: disclosure("tags")) {
                    ForEach(workspace.status?.references.filter(\.isTag) ?? []) { reference in
                        referenceRow(reference)
                    }
                } label: { Label("Теги", systemImage: "tag") }
            }
            Section("Управление") {
                row(.remotes)
                row(.worktrees)
                if workspace.status?.isBare != true { row(.submodules) }
                row(.statistics)
                if workspace.githubProject != nil { row(.github) }
                row(.console)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            Menu {
                Button("Открыть…") { workspace.openFolder() }
                Button("Клонировать…") { workspace.clone() }
                Button("Клонировать с GitHub…") { workspace.cloneGitHub() }
                Button("Создать…") { workspace.initialize() }
                if !workspace.recent.isEmpty {
                    Divider()
                    ForEach(workspace.recent, id: \.self) { path in
                        Button(URL(filePath: path).lastPathComponent) { workspace.open(URL(filePath: path)) }
                            .help(path)
                    }
                }
                Divider()
                Button("Закрыть репозиторий") { workspace.close() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    Text(workspace.repository?.root.lastPathComponent ?? InterfaceLanguage.translate("Репозиторий", locale: locale))
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(9)
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .disabled(workspace.busy != nil)
        }
    }

    private func disclosure(_ key: String, initiallyExpanded: Bool = false) -> Binding<Bool> {
        Binding(get: { workspace.layout.sidebarDisclosures?[key] ?? initiallyExpanded },
                set: { workspace.layout.sidebarDisclosures = (workspace.layout.sidebarDisclosures ?? [:]).merging([key: $0]) { _, new in new } })
    }

    private func row(_ page: Page, badge: Int? = nil) -> some View {
        let title = InterfaceLanguage.translate(page.title, locale: locale)
        return HStack {
            Label(title, systemImage: page.icon).lineLimit(2)
            Spacer(minLength: 0)
            if let badge, badge > 0 { Text(badge, format: .number).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
        }
        .tag(page)
        .help(title)
        .accessibilityIdentifier("repository.page." + String(describing: page))
    }

    private func referenceRow(_ reference: GitRef) -> some View {
        Label(reference.name, systemImage: reference.isCurrent ? "checkmark.circle.fill" : reference.isTag ? "tag" : "circle")
            .lineLimit(1)
            .tag(Page.reference(reference.id))
            .contextMenu { ReferenceMenu(workspace: workspace, reference: reference) }
    }
}

#if DEBUG
#Preview {
    Sidebar(workspace: PreviewFixtures.workspace()).frame(width: 250, height: 650)
}
#endif
