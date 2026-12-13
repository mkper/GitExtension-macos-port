import GitCore
import SwiftUI

struct GitHubView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    @Environment(\.openURL) private var openURL
    @State private var filter = "open"
    @State private var token = ""
    @State private var showToken = false
    @State private var editing = false
    @State private var busy = false
    @State private var message = ""
    @State private var pulls: [GitHubPullRequest] = []
    @State private var selected: Int?
    @State private var nextPage = 1
    @State private var reload = 0

    private var repository: GitHubRepository? { workspace.githubProject }
    private var current: GitHubPullRequest? { pulls.first { $0.id == selected } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(repository?.slug ?? "GitHub").font(.callout.monospaced()).lineLimit(1)
                Spacer()
                Picker("Состояние", selection: $filter) {
                    Text("Открытые").tag("open")
                    Text("Закрытые").tag("closed")
                    Text("Все").tag("all")
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 215)
                Button { showToken = true } label: { Label("Токен", systemImage: "key") }
                Menu("Репозиторий") {
                    Button("Добавить upstream") { addUpstream() }
                    Button("Создать форк…") { confirmFork() }
                    if let repository { Link("Открыть на GitHub", destination: repository.webURL) }
                }
                .disabled(repository == nil || busy)
                Button("Новый pull request…") { editing = true }
                    .buttonStyle(.borderedProminent).disabled(repository == nil || busy)
            }
            .padding(12)
            Divider()
            if let repository {
                HSplitView {
                    VStack(spacing: 0) {
                        List(pulls, selection: $selected) { pull in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(pull.title).fontWeight(.medium).lineLimit(2)
                                Text("#\(pull.number)  ·  \(pull.user?.login ?? "")").font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            .tag(pull.id).padding(.vertical, 5)
                        }
                        .listStyle(.plain)
                        if nextPage > 0 && !pulls.isEmpty {
                            Button("Загрузить ещё") { Task { await load(repository, reset: false) } }.padding(8).disabled(busy)
                        }
                    }
                    .frame(minWidth: 235, idealWidth: 290, maxWidth: 340)
                    if let current {
                        pullDetail(current)
                    } else if busy {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView(pulls.isEmpty ? "Нет pull requests" : "Выберите pull request", systemImage: "arrow.triangle.pull",
                                               description: Text(language.text(message)))
                    }
                }
                .task(id: [repository.slug, filter, String(reload)]) { await load(repository, reset: true) }
            } else {
                ContentUnavailableView("GitHub-репозиторий не настроен", systemImage: "network",
                                       description: Text("Добавьте адрес github.com в разделе удалённых репозиториев."))
            }
        }
        .sheet(isPresented: $showToken) { tokenSheet }
        .sheet(isPresented: $editing) {
            if let repository {
                NewPullView(repository: repository, head: pullHead(repository), onCreate: {
                    selected = $0.id
                    reload += 1
                })
            }
        }
    }

    private func pullDetail(_ pull: GitHubPullRequest) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(pull.title).font(.title2.bold())
                HStack {
                    RefBadge(label: "#" + String(pull.number))
                    Text(LocalizedStringKey(pull.draft == true ? "Черновик" : pull.state == "open" ? "Открыт" : "Закрыт"))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Link("Открыть на GitHub", destination: pull.htmlUrl)
                }
                Text(pull.head.label + "  →  " + pull.base.label)
                    .font(.callout.monospaced()).textSelection(.enabled)
                Divider()
                Text(pull.body?.nonEmpty ?? language.text("Нет описания.")).textSelection(.enabled)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tokenSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Токен GitHub").font(.title2.bold())
            Text("Токен хранится в Связке ключей и используется для запросов к api.github.com.")
                .foregroundStyle(.secondary)
            SecureField("Персональный токен", text: $token).textFieldStyle(.roundedBorder)
            HStack {
                Button("Удалить сохранённый токен", role: .destructive) {
                    saveToken(remove: true)
                }
                Spacer()
                Button("Отмена") { token = ""; showToken = false }.keyboardShortcut(.cancelAction)
                Button("Сохранить") { saveToken(remove: false) }.buttonStyle(.borderedProminent)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22).frame(width: 510)
    }

    private func saveToken(remove: Bool) {
        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
        token = ""
        showToken = false
        Task {
            do {
                if remove { try await GitHubToken.remove() }
                else { try await GitHubToken.write(value) }
                reload += 1
            } catch {
                workspace.notice = Notice(title: "Связка ключей", message: language.message(error))
            }
        }
    }

    private func pullHead(_ destination: GitHubRepository) -> String {
        guard let branch = workspace.status?.references.first(where: \.isCurrent)?.name else { return "" }
        let origin = workspace.status?.remotes.first { $0.name == "origin" }.flatMap { GitHubRepository($0.fetchURL) }
        return origin.map { $0.owner == destination.owner ? branch : $0.owner + ":" + branch } ?? branch
    }

    private func load(_ repository: GitHubRepository, reset: Bool) async {
        if !reset && (busy || nextPage == 0) { return }
        if reset { pulls = []; nextPage = 1 }
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            let data = try await GitHub(token: GitHubToken.read()).pulls(repository, state: filter, page: nextPage)
            guard !Task.isCancelled else { return }
            pulls.append(contentsOf: data)
            nextPage = data.count == 30 ? nextPage + 1 : 0
            if selected == nil, let first = pulls.first { selected = first.id }
            message = ""
        } catch {
            if !Task.isCancelled { message = language.message(error) }
        }
    }

    private func addUpstream() {
        guard let repository = workspace.githubOrigin, let local = workspace.repository else { return }
        workspace.perform("Добавление upstream") {
            let project = try await GitHub(token: GitHubToken.read()).project(repository)
            guard let parent = project.parent else { throw GitError(localized: "GitHub не указал родительский репозиторий.") }
            _ = try await workspace.record(local, ["remote", "add", "--", "upstream", parent.cloneUrl.absoluteString])
        }
    }

    private func confirmFork() {
        guard let repository else { return }
        workspace.prompt = Prompt("Создать форк на GitHub", repository.slug, label: "Создать форк") { _ in
            workspace.perform("Создание форка", refresh: false) {
                let project = try await GitHub(token: GitHubToken.read()).fork(repository)
                workspace.notice = Notice(title: "GitHub принял запрос", message: project.fullName)
                openURL(project.htmlUrl)
            }
        }
    }
}

#if DEBUG
#Preview {
    GitHubView(workspace: PreviewFixtures.workspace()).frame(width: 680, height: 475)
}
#endif
