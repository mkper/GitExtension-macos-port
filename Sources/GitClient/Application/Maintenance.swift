import Foundation
import GitCore

extension Workspace {
    var commitCheckProject: CommitCheckProject? {
        let remotes = status?.remotes ?? []
        let preferred = [remotes.first { $0.name == "upstream" }, remotes.first { $0.name == "origin" }].compactMap { $0 }
        return (preferred + remotes).lazy.compactMap { CommitCheckProject(remote: $0.fetchURL) }.first
    }

    var githubOrigin: GitHubRepository? {
        let remotes = status?.remotes ?? []
        let origin = remotes.first { $0.name == "origin" }
        return ([origin].compactMap { $0 } + remotes).lazy.compactMap { self.githubRemote($0.fetchURL) }.first
    }

    var githubProject: GitHubRepository? {
        status?.remotes.first { $0.name == "upstream" }.flatMap { githubRemote($0.fetchURL) } ?? githubOrigin
    }

    private func githubRemote(_ address: String) -> GitHubRepository? {
        guard address.contains("://") || address.lowercased().hasPrefix("git@github.com:") else { return nil }
        return GitHubRepository(address)
    }

    func cloneGitHub() {
        prompt = Prompt("Клонировать с GitHub", "Укажите имя владельца и репозитория или адрес github.com.",
                        label: "Продолжить", fields: [.init("slug", "Репозиторий", placeholder: "owner/repository")]) { fields in
            guard let raw = fields["slug"], let project = GitHubRepository(raw) else {
                self.notice = Notice(title: "GitHub", message: "Укажите репозиторий в формате owner/repository.")
                return
            }
            self.clone(from: project)
        }
    }

    func editMailmap() {
        guard let repository else { return }
        prompt = Prompt("Привязать имя автора", "Git будет использовать новое имя в истории и статистике после добавления правила в .mailmap.",
                        label: "Добавить", fields: [.init("name", "Имя"), .init("email", "Основной email"),
                                                   .init("previous", "Прежний email")]) { fields in
            guard let name = fields["name"], let email = fields["email"], let previous = fields["previous"] else { return }
            self.appendRule(file: ".mailmap", value: "\(name) <\(email)> <\(previous)>", repository: repository)
        }
    }

    private func appendRule(file: String, value: String, repository: any RepositoryAccess) {
        perform(language.format("Обновление %@", file)) {
            let url = repository.root.appending(path: file, directoryHint: .notDirectory)
            let current: Data
            do {
                let info = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
                guard info.isSymbolicLink != true, info.isRegularFile == true else {
                    throw GitError(localized: "\(file) должен быть обычным файлом.")
                }
                current = try Data(contentsOf: url)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                current = Data()
            }
            let prefix = current.isEmpty || current.last == 10 ? "" : "\n"
            try (current + Data((prefix + value + "\n").utf8)).write(to: url, options: .atomic)
        }
    }

    func pushTag(_ reference: GitRef) {
        prompt = Prompt("Отправить тег", reference.name, label: "Push",
                        fields: [.init("remote", "Удалённый репозиторий", value: status?.remotes.first?.name ?? "")]) { fields in
            guard let remote = fields["remote"] else { return }
            self.run("Отправка тега", ["push", "--", remote, reference.id])
        }
    }

    func compareOnGitHub() {
        let current = status?.references.first(where: \.isCurrent)?.name ?? ""
        prompt = Prompt("Создать pull request", "GitHub откроет страницу сравнения веток, где можно заполнить и отправить запрос.",
                        label: "Открыть GitHub", fields: [.init("base", "Базовая ветка", placeholder: "main"),
                                                       .init("head", "Ветка изменений", value: current)]) { fields in
            guard let base = fields["base"], let head = fields["head"],
                  var url = self.githubComponents() else { return }
            url.path += "/compare/" + base + "..." + head
            url.queryItems = [.init(name: "expand", value: "1")]
            if let url = url.url { self.dependencies.desktop.openURL(url) }
        }
    }

    func githubComponents() -> URLComponents? {
        guard let project = githubProject else {
            notice = Notice(title: "GitHub", message: "Добавьте удалённый репозиторий с адресом github.com.")
            return nil
        }
        return URLComponents(url: project.webURL, resolvingAgainstBaseURL: false)
    }

    func setKeychainHelper() {
        prompt = Prompt("Хранить учётные данные в Связке ключей",
                        "Git будет использовать macOS Keychain для HTTPS-доступа к этому репозиторию.",
                        label: "Включить") { _ in
            self.run("Настройка Связки ключей", ["config", "--local", "--replace-all", "credential.helper", "osxkeychain"])
        }
    }
}
