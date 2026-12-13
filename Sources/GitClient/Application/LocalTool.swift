import Foundation
import GitCore

struct LocalTool: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var executable: String
    var arguments: String
    var availableForSubmodules: Bool = false
}

extension Workspace {
    func launchTool(_ tool: LocalTool) {
        guard let repository else { return }
        perform(tool.title, refresh: true) {
            try await self.runLocalTool(tool, in: repository.root)
            self.page = .console
        }
    }

    private func runLocalTool(_ tool: LocalTool, in directory: URL) async throws {
        let args = try argumentVector(tool.arguments, removeGitPrefix: false)
        let executable = URL(filePath: tool.executable)
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw GitError(localized: "Исполняемый файл не найден: \(executable.path)")
        }
        let command = [executable.path] + args
        do {
            let result = try await Git.launch(executable, arguments: args, directory: directory)
            appendEntry(command, [result.output, result.errors].compactMap(\.nonEmpty).joined(separator: "\n"), false, isGit: false)
        } catch {
            appendEntry(command, self.language.message(error), true, isGit: false)
            throw error
        }
    }

    func updateAndBuild(_ tool: LocalTool) {
        guard let repository else { return }
        prompt = Prompt("Обновить и собрать подмодули", tool.executable, label: "Обновить и запустить") { _ in
            self.perform("Сборка подмодулей") {
                _ = try await self.record(repository, ["submodule", "update", "--init", "--recursive"])
                let paths = try await repository.commands.text(["config", "--file", ".gitmodules", "-z", "--get-regexp", "^submodule\\..*\\.path$"], accepting: [0, 1])
                for record in paths.split(separator: "\0") {
                    let parts = record.split(separator: "\n", maxSplits: 1)
                    guard parts.count == 2 else { continue }
                    try await self.runLocalTool(tool, in: repository.root.appending(path: String(parts[1])))
                }
            }
        }
    }

    func launchGource() {
        guard let repository else { return }
        guard let binary = pickFile("Выбрать исполняемый файл Gource") else { return }
        prompt = Prompt("Визуализация Gource", repository.root.path, label: "Открыть",
                        fields: [.init("args", "Дополнительные аргументы", required: false)]) { fields in
            self.launchTool(LocalTool(title: "Gource", executable: binary.path, arguments: fields["args"] ?? ""))
        }
    }

    func openInIDE() {
        guard let repository else { return }
        if let saved = dependencies.defaults.string(forKey: "externalIDE"), FileManager.default.fileExists(atPath: saved) {
            dependencies.desktop.openInApplication(repository.root, URL(filePath: saved))
        } else {
            chooseIDE()
        }
    }

    func chooseIDE() {
        guard let repository, let app = dependencies.desktop.chooseApplication(language.text("Выбрать редактор или IDE")) else { return }
        dependencies.defaults.set(app.path, forKey: "externalIDE")
        dependencies.desktop.openInApplication(repository.root, app)
    }

    func gerritPush() {
        prompt = Prompt("Отправить на ревью в Gerrit", "Git отправит HEAD в пространство refs/for.",
                        label: "Отправить", fields: [
                            .init("remote", "Удалённый репозиторий", value: status?.remotes.first?.name ?? ""),
                            .init("branch", "Целевая ветка", value: status?.branch ?? "")
                        ]) { fields in
            guard let repository = self.repository, let remote = fields["remote"], let branch = fields["branch"] else { return }
            self.perform("Отправка в Gerrit") {
                _ = try await repository.commands.run(["check-ref-format", "refs/heads/" + branch])
                _ = try await self.record(repository, ["push", "--", remote, "HEAD:refs/for/" + branch])
            }
        }
    }

    func gerritReview() {
        prompt = Prompt("Открыть набор изменений Gerrit", "Укажите номера change и patch set.", label: "Получить",
                        fields: [.init("remote", "Удалённый репозиторий", value: status?.remotes.first?.name ?? ""),
                                 .init("change", "Номер change"), .init("patch", "Номер patch set")]) { fields in
            guard let repository = self.repository, let remote = fields["remote"],
                  let rawChange = fields["change"], let change = Int(rawChange), change > 0,
                  let rawPatch = fields["patch"], let patch = Int(rawPatch), patch > 0 else {
                self.notice = Notice(title: "Gerrit", message: "Введите положительные номера change и patch set.")
                return
            }
            let reference = "refs/changes/" + String(format: "%02d", change % 100) + "/\(change)/\(patch)"
            self.perform("Получение ревью Gerrit") {
                _ = try await self.record(repository, ["fetch", "--", remote, reference])
                _ = try await self.record(repository, ["switch", "--detach", "FETCH_HEAD"])
            }
        }
    }
}
