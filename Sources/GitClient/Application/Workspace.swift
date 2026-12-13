import Foundation
import GitCore
import Observation

@MainActor
@Observable
final class Workspace {
    var repository: (any RepositoryAccess)?
    var status: RepositoryStatus?
    var statusRevision = 0
    var page: Page? = .history { didSet { updateLayout() } }
    var layout = WorkspaceLayout() { didSet { persistLayout() } }
    private var storesLayout = false
    @ObservationIgnored private let layoutStore: WorkspaceLayoutStore
    var filter = HistoryFilter() { didSet { updateLayout() } }
    var limit = 300
    var commits: [Commit] = []
    var graph: [GraphRow] = []
    var selectedCommit: String? { didSet { updateLayout() } }
    var comparisonBase: String? { didSet { updateLayout() } }
    var entries: [CommandEntry] = []
    var busy: String?
    var progress = false
    var notice: Notice?
    var prompt: Prompt?
    var fileInspection: FileInspection?
    var rebasePlan: RebasePlan?
    var showsSSH = false
    var showsGroups = false
    var showsLocalTools = false
    var branchBatch: BranchBatch?
    var ignoreRequest: IgnoreRequest?
    var repositoryGroups: [RepositoryGroup] {
        didSet { dependencies.defaults.set(try? JSONEncoder().encode(repositoryGroups), forKey: "repositoryGroups") }
    }
    var localTools: [LocalTool] {
        didSet { dependencies.defaults.set(try? JSONEncoder().encode(localTools), forKey: "localTools") }
    }
    var recent: [String]
    @ObservationIgnored let dependencies: WorkspaceDependencies
    @ObservationIgnored private var operationTask: Task<Void, Never>?
    @ObservationIgnored private var historyRevision = 0
    @ObservationIgnored private var statusRequest = 0
    @ObservationIgnored private var pendingObservedChange = false

    @ObservationIgnored private let gitExecutable: URL?
    @ObservationIgnored private let languageOverride: InterfaceLanguage?

    var language: InterfaceLanguage {
        languageOverride ?? dependencies.defaults.string(forKey: "interfaceLanguage")
            .flatMap(InterfaceLanguage.init(rawValue:)) ?? .russian
    }

    init(dependencies: WorkspaceDependencies, gitExecutable: URL? = nil, layoutFile: URL? = nil, language: InterfaceLanguage? = nil) {
        languageOverride = language
        self.gitExecutable = gitExecutable
        self.dependencies = dependencies
        let defaults = dependencies.defaults
        layoutStore = WorkspaceLayoutStore(defaults: defaults, layoutFile: layoutFile)
        repositoryGroups = Self.decodeDefaults("repositoryGroups", defaults)
        localTools = Self.decodeDefaults("localTools", defaults)
        recent = defaults.stringArray(forKey: "recentRepositories") ?? []
    }

    private static func decodeDefaults<Item: Decodable>(_ key: String, _ defaults: UserDefaults) -> [Item] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Item].self, from: data)) ?? []
    }

    var executable: URL {
        gitExecutable ?? URL(filePath: dependencies.defaults.string(forKey: "gitExecutable")?.nonEmpty ?? "/usr/bin/git")
    }

    var watchLocation: RepositoryWatchLocation? {
        repository.map { .init(root: $0.root, gitDir: $0.gitDir, commonGitDir: $0.commonGitDir) }
    }

    func observe(_ location: RepositoryWatchLocation) async {
        for await _ in dependencies.watcher.changes(at: location) {
            guard !Task.isCancelled, watchLocation == location else { return }
            if busy != nil { pendingObservedChange = true }
            else { await reload(reportErrors: false) }
        }
    }

    func pickDirectory(_ title: String, button: String) -> URL? {
        dependencies.desktop.open(language.text(title), language.text(button), nil, false, true, false).first
    }

    func pickFile(_ title: String) -> URL? {
        dependencies.desktop.open(language.text(title), nil, nil, true, false, false).first
    }

    func saveFile(_ filename: String) -> URL? { dependencies.desktop.save(filename) }

    func openFolder() {
        guard let url = pickDirectory("Открыть Git-репозиторий", button: "Открыть") else { return }
        open(url)
    }

    func open(_ url: URL, remember: Bool = true) {
        perform("Открытие репозитория", refresh: false) {
            let repository = try await self.dependencies.openRepository(url, self.executable)
            await self.install(repository, remember: remember)
        }
    }

    func initialize() {
        guard let folder = pickDirectory("Создать репозиторий", button: "Выбрать") else { return }
        prompt = Prompt("Создать репозиторий", folder.path, label: "Создать",
                        fields: [.init("branch", "Начальная ветка", value: "main")]) { fields in
            guard let branch = fields["branch"] else { return }
            self.perform("Создание репозитория", refresh: false) {
                let git = self.dependencies.git(folder, self.executable)
                _ = try await git.run(["init", "--initial-branch=\(branch)"])
                await self.install(try await self.dependencies.openRepository(folder, self.executable))
            }
        }
    }

    func clone(from project: GitHubRepository? = nil) {
        prompt = Prompt("Клонировать репозиторий", "Укажите адрес репозитория и имя папки назначения.", label: "Клонировать",
                        fields: [.init("url", "Адрес", value: project?.cloneURL ?? "", placeholder: "https://… или git@…"),
                                 .init("name", "Имя папки", value: project?.name ?? ""),
                                 .init("branch", "Ветка", required: false),
                                 .init("depth", "Глубина истории", required: false)]) { fields in
            guard let address = fields["url"], let name = fields["name"], name != ".", name != "..",
                  !name.contains("/") else {
                self.notice = Notice(title: "Клонирование", message: "Укажите имя одной папки.")
                return
            }
            guard let folder = self.pickDirectory("Выбрать папку для клонирования", button: "Выбрать") else { return }
            self.perform("Клонирование репозитория", refresh: false) {
                let target = folder.appending(path: name, directoryHint: .isDirectory)
                var args = ["clone", "--recurse-submodules"]
                if let branch = fields["branch"]?.nonEmpty { args += ["--branch", branch] }
                if let depth = fields["depth"]?.nonEmpty { args += ["--depth", depth] }
                _ = try await self.dependencies.git(folder, self.executable).run(args + ["--", address, target.path])
                await self.install(try await self.dependencies.openRepository(target, self.executable))
            }
        }
    }

    var lastRepository: URL? { layoutStore.lastRepository }

    private func updateLayout() {
        guard storesLayout else { return }
        var next = layout
        next.page = page ?? .history
        next.historyFilter = filter
        next.selectedCommit = selectedCommit
        next.comparisonBase = comparisonBase
        if next != layout { layout = next }
    }

    private func persistLayout() {
        if storesLayout, let root = repository?.root { layoutStore.save(layout, for: root) }
    }

    func close() {
        guard busy == nil else { return }
        if repository?.root.path == layoutStore.lastRepository?.path { layoutStore.lastRepository = nil }
        storesLayout = false
        repository = nil
        status = nil
        resetHistory()
        entries = []
    }

    private func resetHistory() {
        pendingObservedChange = false
        historyRevision += 1
        filter = HistoryFilter()
        page = .history
        comparisonBase = nil
        commits = []
        graph = []
        selectedCommit = nil
    }

    private func install(_ value: any RepositoryAccess, remember: Bool = true) async {
        storesLayout = false
        repository = value
        status = nil
        entries = []
        resetHistory()
        let keepLayout = remember || layoutStore.layoutFile != nil
        layout = keepLayout ? layoutStore.load(for: value.root) : WorkspaceLayout()
        page = layout.page
        filter = layout.historyFilter
        selectedCommit = layout.selectedCommit
        comparisonBase = layout.comparisonBase
        storesLayout = keepLayout
        if remember {
            layoutStore.lastRepository = value.root
            recent = [value.root.path] + recent.filter { $0 != value.root.path }
            recent = Array(recent.prefix(15))
            dependencies.defaults.set(recent, forKey: "recentRepositories")
        }
        await reload()
    }

    func forget(_ path: String) {
        recent.removeAll { $0 == path }
        dependencies.defaults.set(recent, forKey: "recentRepositories")
    }

    func select(_ value: Page) {
        page = value
        switch value {
        case .reference(let ref):
            filter.ref = ref
            filter.includeReflog = false
        case .history:
            filter.ref = nil
            filter.includeReflog = false
        default: return
        }
        comparisonBase = nil
        Task { await reloadHistory() }
    }

    func refresh() {
        guard busy == nil else { return }
        Task { await reload() }
    }

    func reload(reportErrors: Bool = true) async {
        guard let repository else { return }
        statusRequest += 1
        let request = statusRequest
        do {
            let snapshot = try await repository.status()
            guard request == statusRequest, self.repository?.root == repository.root, !Task.isCancelled else { return }
            status = snapshot
            statusRevision += 1
            await reloadHistory(reportErrors: reportErrors)
        } catch {
            if reportErrors, request == statusRequest, !Task.isCancelled, self.repository?.root == repository.root {
                notice = Notice(title: "Обновление репозитория", message: self.language.message(error))
            }
        }
    }

    func reloadHistory(reportErrors: Bool = true) async {
        guard let repository else { return }
        historyRevision += 1
        let generation = historyRevision
        progress = true
        defer { if generation == historyRevision { progress = false } }
        do {
            let history = try await repository.history(filter, limit: limit)
            guard generation == historyRevision, !Task.isCancelled else { return }
            commits = history
            graph = RevisionGraph.rows(history)
            if !history.contains(where: { $0.id == selectedCommit }) {
                selectedCommit = history.first?.id
            }
        } catch {
            if reportErrors, generation == historyRevision, !Task.isCancelled {
                notice = Notice(title: "История", message: self.language.message(error))
            }
        }
    }

    func perform(_ title: String, refresh: Bool = true, work: @escaping @MainActor () async throws -> Void) {
        guard busy == nil else { return }
        busy = title
        operationTask = Task {
            do {
                try await work()
            } catch {
                if !Task.isCancelled {
                    notice = Notice(title: title, message: self.language.message(error))
                }
            }
            let cancelled = Task.isCancelled
            if refresh && !cancelled { await reload() }
            busy = nil
            operationTask = nil
            if pendingObservedChange || (refresh && cancelled) {
                pendingObservedChange = false
                await reload(reportErrors: false)
            }
        }
    }

    func cancel() { operationTask?.cancel() }

    func run(_ title: String, _ args: [String], environment: [String: String] = [:]) {
        guard let repository else { return }
        perform(title) { _ = try await self.record(repository, args, environment: environment) }
    }

    @discardableResult
    func record(_ repository: any RepositoryAccess, _ args: [String], environment: [String: String] = [:],
                accepting codes: Set<Int32> = [0]) async throws -> GitResult {
        do {
            let result = try await repository.commands.run(args, environment: environment, accepting: codes)
            appendEntry(args, [result.output, result.errors].compactMap(\.nonEmpty).joined(separator: "\n"), false)
            return result
        } catch {
            appendEntry(args, self.language.message(error), true)
            throw error
        }
    }

    func appendEntry(_ args: [String], _ output: String, _ failed: Bool, isGit: Bool = true) {
        entries.insert(CommandEntry(args: args, isGit: isGit, output: output, failed: failed), at: 0)
        if entries.count > 100 { entries.removeLast() }
    }

    func stage(_ changes: [Change], _ staged: Bool) {
        guard let repository else { return }
        perform(staged ? "Добавление в индекс" : "Удаление из индекса") {
            try await repository.changeStage(changes, stage: staged)
        }
    }

    func navigateTo(_ object: String) {
        guard let repository else { return }
        perform("Переход к коммиту", refresh: false) {
            let revision = try await repository.commands.verifyRevision(object)
            if !self.commits.contains(where: { $0.id == revision }) {
                self.filter = HistoryFilter()
                self.filter.ref = revision
                await self.reloadHistory()
            }
            self.page = .history
            self.selectedCommit = revision
        }
    }

    func confirm(_ title: String, detail: String, label: String = "Удалить", args: [String]) {
        prompt = Prompt(title, detail, label: label, destructive: true) { _ in self.run(title, args) }
    }

    func reveal() {
        guard let root = repository?.root else { return }
        dependencies.desktop.reveal(root)
    }

    func openTerminal() {
        if let root = repository?.root { dependencies.desktop.openTerminal(root) }
    }

    func copy(_ text: String) { dependencies.desktop.copy(text) }

    func showResult(_ title: String, _ args: [String], accepting: Set<Int32> = [0]) {
        guard let repository else { return }
        perform(title, refresh: false) {
            _ = try await self.record(repository, args, accepting: accepting)
            self.page = .console
        }
    }

    func argumentVector(_ text: String, removeGitPrefix: Bool = true) throws -> [String] {
        var arguments: [String] = []
        var argument = ""
        var quote: Character?
        var escaping = false
        var started = false
        for character in text {
            if escaping {
                argument.append(character)
                escaping = false
            } else if character == "\\" && quote != "'" {
                escaping = true
                started = true
            } else if let active = quote {
                if active == character { quote = nil } else { argument.append(character) }
            } else if character == "'" || character == "\"" {
                quote = character
                started = true
            } else if character.isWhitespace {
                if started { arguments.append(argument) }
                argument = ""
                started = false
            } else {
                argument.append(character)
                started = true
            }
        }
        guard quote == nil, !escaping else { throw GitError(localized: "Закройте кавычки или завершите экранирование.") }
        if started { arguments.append(argument) }
        if removeGitPrefix, arguments.first == "git" { arguments.removeFirst() }
        return arguments
    }
}
