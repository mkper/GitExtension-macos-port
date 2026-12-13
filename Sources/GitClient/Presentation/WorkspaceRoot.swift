import GitCore
import SwiftUI
import UniformTypeIdentifiers

struct WorkspaceRoot: View {
    @State private var workspace: Workspace
    @AppStorage("autoRefresh") private var autoRefresh = true

    private let options: LaunchOptions
    @State private var started = false

    init(dependencies: WorkspaceDependencies, options: LaunchOptions = LaunchOptions()) {
        self.options = options
        _workspace = State(initialValue: Workspace(dependencies: dependencies, gitExecutable: options.gitExecutable, layoutFile: options.layoutFile,
                                                     language: options.language ?? (options.isolated ? .russian : nil)))
    }
    @Environment(\.scenePhase) private var phase
    @Environment(\.appearsActive) private var isActive
    private let finder = FinderRequests.shared
    @AppStorage("historyLimit") private var historyLimit = 300
    @AppStorage("fetchSeconds") private var fetchSeconds = 0
    @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.russian
    @AppStorage("appearance") private var appearance = "system"

    var body: some View {
        @Bindable var model = workspace
        Group {
            if let repository = workspace.repository {
                repositoryWorkspace(repository)
                    .toolbar { toolbar }
                    .navigationTitle(repository.root.lastPathComponent)
            } else {
                WelcomeView(workspace: workspace)
                    .navigationTitle("Git для macOS")
            }
        }
        .preferredColorScheme(effectiveAppearance == "dark" ? .dark : effectiveAppearance == "light" ? .light : nil)
        .focusedSceneValue(\.workspace, workspace)
        .sheet(item: $model.ignoreRequest) { request in
            if let repository = workspace.repository {
                IgnoreEditor(workspace: workspace, root: repository.root, request: request)
                    .environment(\.locale, effectiveLanguage.locale)
            }
        }
        .sheet(item: $model.prompt) { prompt in
            PromptView(prompt: prompt).environment(\.locale, effectiveLanguage.locale)
        }
        .sheet(item: $model.fileInspection) { item in
            if let repository = workspace.repository {
                FileInspectionView(repository: repository, item: item)
                    .environment(\.locale, effectiveLanguage.locale)
            }
        }
        .sheet(item: $model.rebasePlan) { plan in RebaseView(workspace: workspace, plan: plan) }
        .sheet(item: $model.branchBatch) { batch in BranchBatchView(workspace: workspace, batch: batch) }
        .sheet(isPresented: $model.showsSSH) { SSHKeyView(workspace: workspace) }
        .sheet(isPresented: $model.showsGroups) { RepositoryGroupsView(workspace: workspace) }
        .sheet(isPresented: $model.showsLocalTools) { LocalToolsView(workspace: workspace, tools: workspace.localTools) }
        .alert(item: $model.notice) { notice in
            Alert(title: Text(effectiveLanguage.text(notice.title)), message: Text(effectiveLanguage.text(notice.message)), dismissButton: .default(Text(verbatim: effectiveLanguage.text("OK"))))
        }
        .task {
            if !options.isolated { FinderService.shared.register() }
            workspace.limit = historyLimit
            guard !started else { return }
            started = true
            if let url = options.repository { workspace.open(url, remember: !options.isolated) }
            else if !options.isolated, let last = workspace.lastRepository, FileManager.default.fileExists(atPath: last.path) {
                workspace.open(last)
            }
        }
        .task(id: autoRefresh ? workspace.watchLocation : nil) {
            if autoRefresh, let location = workspace.watchLocation { await workspace.observe(location) }
        }
        .onChange(of: historyLimit) { _, value in workspace.limit = value }
        .task(id: fetchSeconds) {
            guard fetchSeconds > 0 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(fetchSeconds)) } catch { return }
                if workspace.status?.remotes.isEmpty == false, workspace.busy == nil {
                    workspace.run("Фоновый Fetch", ["fetch", "--all", "--prune"])
                }
            }
        }
        .onChange(of: phase) { _, value in if value == .active { workspace.refresh() } }
        .onChange(of: finder.directory, initial: true) { _, _ in handleFinderRequest() }
        .onChange(of: isActive) { _, _ in handleFinderRequest() }
        .onChange(of: workspace.busy) { _, _ in handleFinderRequest() }
        .onOpenURL { url in if url.isFileURL { workspace.open(url) } }
        .environment(\.locale, effectiveLanguage.locale)
    }

    private func repositoryWorkspace(_ repository: any RepositoryAccess) -> some View {
        GeometryReader { geometry in
            if workspace.layout.sidebarVisible {
                let width = max(1, geometry.size.width - 9)
                PersistedSplit(axis: .horizontal, fraction: Binding(
                    get: { workspace.layout.sidebarWidth / width },
                    set: { workspace.layout.sidebarWidth = min(350, max(205, $0 * width)) }
                ), initial: 230 / width, primaryMinimum: 205, secondaryMinimum: 590,
                   primaryMaximum: 350, accessibilityID: "repository.sidebar.split") {
                    Sidebar(workspace: workspace)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.bar)
                } secondary: {
                    repositoryDetail(repository)
                }
            } else {
                repositoryDetail(repository)
            }
        }
    }

    private func repositoryDetail(_ repository: any RepositoryAccess) -> some View {
        VStack(spacing: 0) {
            repositoryHeader(repository)
            Divider()
            if let operation = workspace.status?.operation { operationBar(operation) }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            statusBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }

    private var effectiveLanguage: InterfaceLanguage { options.language ?? (options.isolated ? .russian : interfaceLanguage) }

    private var effectiveAppearance: String { options.appearance ?? appearance }

    private func handleFinderRequest() {
        guard let directory = finder.directory, isActive, workspace.busy == nil else { return }
        finder.directory = nil
        workspace.open(directory)
    }

    @ViewBuilder private var content: some View {
        switch workspace.page ?? .history {
        case .history, .reference:
            HistoryView(workspace: workspace)
        case .reflog:
            ReflogView(workspace: workspace)
        case .working:
            WorkingView(workspace: workspace)
        case .stashes, .worktrees, .remotes, .submodules, .references:
            RepositoryLists(workspace: workspace)
        case .console:
            ConsoleView(workspace: workspace)
        case .statistics:
            StatisticsView(repository: workspace.repository)
        case .github:
            GitHubView(workspace: workspace)
        }
    }

    private func repositoryHeader(_ repository: any RepositoryAccess) -> some View {
        HStack(spacing: 13) {
            Image(systemName: workspace.page?.icon ?? Page.history.icon)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 45, height: 45)
                .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(InterfaceLanguage.translate(workspace.page?.title ?? "История", locale: effectiveLanguage.locale))
                    .font(.system(size: 23, weight: .bold))
                    .lineLimit(1)
                Text(repository.root.path(percentEncoded: false))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if let branch = workspace.status?.branch, !branch.isEmpty {
                Label(branch, systemImage: "arrow.triangle.branch")
                    .font(.subheadline.monospaced())
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(.quaternary.opacity(0.65), in: Capsule())
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 22)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                workspace.layout.sidebarVisible.toggle()
            } label: {
                Image(systemName: "sidebar.left")
            }
            .help(LocalizedStringKey(workspace.layout.sidebarVisible ? "Скрыть боковую панель" : "Показать боковую панель"))
            .accessibilityIdentifier("repository.sidebar.toggle")
            Button { workspace.refresh() } label: { Label("Обновить", systemImage: "arrow.clockwise") }
                .help("Обновить репозиторий")
                .disabled(workspace.busy != nil)
            Button { workspace.run("Fetch", ["fetch", "--all", "--prune"]) } label: {
                Label("Fetch", systemImage: "arrow.down.to.line")
            }
            .disabled(workspace.status?.remotes.isEmpty != false || workspace.busy != nil)
            Menu {
                Button("Pull с fast-forward") { workspace.run("Pull", ["pull", "--ff-only"]) }
                Button("Pull со слиянием…") { workspace.pullOptions(rebase: false) }
                Button("Pull с rebase…") { workspace.pullOptions(rebase: true) }
            } label: { Label("Pull", systemImage: "arrow.down.circle") }
                .help("Получить и интегрировать изменения")
                .disabled(workspace.status?.remotes.isEmpty != false || workspace.busy != nil || workspace.status?.isBare == true)
            Menu {
                Button("Push в upstream") { workspace.run("Push", ["push"]) }
                Button("Выбрать ветку…") { workspace.pushOptions() }
                Button("Push с тегами") { workspace.run("Push", ["push", "--follow-tags"]) }
                Button("Force-with-lease…") { workspace.pushOptions(force: true) }
            } label: { Label("Push", systemImage: "arrow.up.circle") }
                .help("Отправить изменения")
                .disabled(workspace.status?.remotes.isEmpty != false || workspace.busy != nil)
            Button { workspace.select(.working) } label: { Label("Коммит", systemImage: "checkmark.circle") }
                .help("Изменения и коммит  ⌘2")
                .disabled(workspace.status?.isBare == true)
            Menu {
                RepositoryMenu(workspace: workspace)
            } label: { Label("Операции", systemImage: "ellipsis.circle") }
                .accessibilityIdentifier("repository.operations")
                .disabled(workspace.busy != nil)
        }
    }

    private var statusBar: some View {
        HStack(spacing: 14) {
            if let busy = workspace.busy {
                ProgressView().controlSize(.small)
                Text(effectiveLanguage.text(busy))
                Button("Отменить") { workspace.cancel() }.buttonStyle(.link)
            } else {
                let count = workspace.status?.changes.count ?? 0
                Image(systemName: count == 0 ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                    .foregroundStyle(count == 0 ? Color.green : Color.orange)
                if workspace.status?.isBare == true {
                    Text("Bare-репозиторий")
                } else if count == 0 {
                    Text("Рабочее дерево чистое")
                } else {
                    Text("Изменено файлов: \(count)")
                }
                if let tracking = workspace.status?.references.first(where: \.isCurrent)?.tracking, !tracking.isEmpty {
                    Text(tracking).monospaced()
                }
            }
            Spacer()
            Button { workspace.select(.console) } label: { Label("Журнал команд", systemImage: "terminal") }
                .buttonStyle(.plain)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .frame(height: 30)
        .background(.bar)
    }

    private func operationBar(_ operation: InProgress) -> some View {
        let title: LocalizedStringKey = switch operation {
        case .merge: "Слияние"
        case .rebase: "Rebase"
        case .cherryPick: "Cherry-pick"
        case .revert: "Revert"
        case .apply: "Применение серии патчей"
        case .bisect: "Bisect"
        }
        return HStack {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fontWeight(.semibold)
            Text("Операция Git в процессе")
            Spacer()
            if operation == .bisect {
                Button("Хороший") { workspace.continueOperation(operation, action: "good") }
                Button("Плохой") { workspace.continueOperation(operation, action: "bad") }
                Button("Завершить") { workspace.continueOperation(operation, action: "reset") }
            } else {
                let unresolved = workspace.status?.changes.filter(\.isConflict).count ?? 0
                Button { workspace.select(.working) } label: {
                    if unresolved > 0 { Text("Конфликты (\(unresolved))") }
                    else { Text("Изменения") }
                }
                Button("Продолжить") { workspace.continueOperation(operation, action: "continue") }
                    .accessibilityIdentifier("operation.continue")
                    .disabled(unresolved > 0)
                if operation != .merge {
                    Button("Пропустить") { workspace.continueOperation(operation, action: "skip") }
                }
                Button("Прервать") { workspace.continueOperation(operation, action: "abort") }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.vertical, 7)
        .padding(.horizontal, 16)
        .background(Color.orange.opacity(0.10))
        .disabled(workspace.busy != nil)
    }
}

#if DEBUG
#Preview("Светлая рабочая область") {
    PreviewFixtures.root(appearance: "light")
}
#Preview("Тёмная рабочая область") {
    PreviewFixtures.root(appearance: "dark")
}
#endif
