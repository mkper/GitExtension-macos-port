import Foundation
import GitCore
import SwiftUI

extension Workspace {
    func newBranch(from ref: String = "HEAD", switchTo: Bool = false) {
        prompt = Prompt(switchTo ? "Создать и переключиться" : "Создать ветку",
                        "Укажите имя ветки и исходную ревизию.", label: "Создать",
                        fields: [.init("name", "Имя ветки"), .init("start", "Исходная ревизия", value: ref,
                                                                 required: status?.hasHead != false)]) { fields in
            guard let repository = self.repository, let name = fields["name"] else { return }
            self.perform("Создание ветки") {
                let source = fields["start"]?.nonEmpty ?? "HEAD"
                if self.status?.hasHead == false {
                    _ = try await self.record(repository, ["check-ref-format", "--branch", name])
                    _ = try await self.record(repository, ["symbolic-ref", "HEAD", "refs/heads/" + name])
                    return
                }
                let object = try await repository.commands.verifyRevision(source)
                let args = switchTo ? ["switch", "-c", name, object] : ["branch", "--", name, object]
                _ = try await self.record(repository, args)
            }
        }
    }

    func orphanBranch() {
        prompt = Prompt("Создать ветку без истории", "Git создаст несвязанную ветку и уберёт отслеживаемые файлы из рабочего дерева.",
                        label: "Создать", destructive: true, fields: [.init("name", "Имя ветки")]) { fields in
            guard let name = fields["name"] else { return }
            self.run("Создание ветки без истории", ["switch", "--orphan", name])
        }
    }

    func switchReference(_ ref: GitRef) {
        if ref.isLocal { run("Переключение ветки", ["switch", "--", ref.name]) }
        else if ref.isRemote { run("Создание отслеживаемой ветки", ["switch", "--track", "--", ref.id]) }
        else { run("Переход к тегу", ["switch", "--detach", "--", ref.id]) }
    }

    func tag(_ object: String = "HEAD") {
        prompt = Prompt("Создать тег", "При пустом сообщении Git создаст легковесный тег.", label: "Создать",
                        fields: [.init("name", "Имя тега"), .init("ref", "Ревизия", value: object),
                                 .init("message", "Сообщение", required: false, multiline: true)]) { fields in
            guard let repository = self.repository, let name = fields["name"], let ref = fields["ref"] else { return }
            self.perform("Создание тега") {
                let id = try await repository.commands.verifyRevision(ref)
                let annotation = fields["message"]?.nonEmpty.map { ["-a", "-m", $0] } ?? []
                _ = try await self.record(repository, ["tag"] + annotation + ["--", name, id])
            }
        }
    }

    func renameBranch(_ ref: GitRef) {
        prompt = Prompt("Переименовать ветку", ref.name, label: "Переименовать",
                        fields: [.init("name", "Новое имя", value: ref.name)]) { fields in
            guard let name = fields["name"] else { return }
            self.run("Переименование ветки", ["branch", "-m", "--", ref.name, name])
        }
    }

    func setUpstream(_ ref: GitRef) {
        prompt = Prompt("Изменить отслеживаемую ветку", ref.name, label: "Сохранить",
                        fields: [.init("upstream", "Отслеживаемая ветка", value: ref.upstream,
                                       placeholder: "origin/main", required: false)]) { fields in
            let value = fields["upstream"] ?? ""
            let args = value.isEmpty ? ["--unset-upstream"] : ["--set-upstream-to=" + value]
            self.run("Настройка upstream", ["branch"] + args + ["--", ref.name])
        }
    }

    func merge(_ suggested: String = "", mode: String = "--ff") {
        prompt = Prompt("Слияние", "Git вольёт выбранную ветку в текущую.", label: "Слить",
                        fields: [.init("ref", "Ветка или ревизия", value: suggested),
                                 .init("message", "Сообщение", required: false)]) { fields in
            let message = fields["message"]?.nonEmpty.map { ["-m", $0] } ?? []
            self.revisionCommand("Слияние", prefix: ["merge", mode] + message, ref: fields["ref"])
        }
    }

    func rebase(_ suggested: String = "", autosquash: Bool = false, onto: Bool = false, preserveMerges: Bool = false) {
        var fields = [PromptField("ref", "Исходная граница", value: suggested)]
        if onto { fields.append(.init("onto", "Новая база")) }
        prompt = Prompt("Rebase", "Git перенесёт коммиты текущей ветки поверх указанной базы.", label: "Перенести",
                        fields: fields) { fields in
            guard let repository = self.repository, let ref = fields["ref"] else { return }
            self.perform("Rebase") {
                let base = try await repository.commands.verifyRevision(ref)
                var args = ["rebase"]
                if preserveMerges { args.append("--rebase-merges") }
                if autosquash { args += ["--interactive", "--autosquash"] }
                if let onto = fields["onto"] {
                    let destination = try await repository.commands.verifyRevision(onto)
                    args += ["--onto", destination]
                }
                _ = try await self.record(repository, args + [base],
                                          environment: ["GIT_SEQUENCE_EDITOR": "true", "GIT_EDITOR": "true"])
            }
        }
    }

    func prepareRebase(_ suggested: String = "") {
        prompt = Prompt("Интерактивный rebase", "Оставьте базу пустой, чтобы включить самый первый коммит.",
                        label: "Продолжить", fields: [.init("base", "База", value: suggested, required: false)]) { fields in
            guard let repository = self.repository else { return }
            self.perform("Подготовка rebase", refresh: false) {
                let head = try await repository.commands.verifyRevision("HEAD")
                let base: String?
                if let ref = fields["base"]?.nonEmpty {
                    let oid = try await repository.commands.verifyRevision(ref)
                    let ancestry = try await repository.commands.run(["merge-base", "--is-ancestor", oid, head], accepting: [0, 1])
                    guard ancestry.status == 0 else { throw GitError(localized: "База должна быть предком HEAD.") }
                    base = oid
                } else {
                    base = nil
                }
                let range = base.map { $0 + ".." + head } ?? head
                let merges = try await repository.commands.text(["rev-list", "--count", "--merges", range])
                if merges.removingFinalNewline != "0" {
                    guard let editor = self.editorCommand else {
                        throw GitError(localized: "В сборке отсутствует вспомогательное приложение GitEditor.")
                    }
                    let result = try await repository.commands.run(
                        ["-c", "rebase.abbreviateCommands=false", "-c", "rebase.instructionFormat=%s",
                         "rebase", "--interactive", "--rebase-merges", "--no-autostash", "--no-update-refs"]
                            + (base.map { [$0] } ?? ["--root"]),
                        environment: ["GIT_SEQUENCE_EDITOR": editor, "MAC_GIT_EDITOR_CAPTURE_TODO": "1"],
                        accepting: [0, 1])
                    let prefix = "GITCLIENT_REBASE_TODO\n"
                    guard let marker = result.output.range(of: prefix) else {
                        if let reason = result.errors.removingFinalNewline.nonEmpty { throw GitError(reason) }
                        throw GitError(localized: "Git не сформировал план rebase.")
                    }
                    let lines = result.output[marker.upperBound...].split(separator: "\n").map(String.init)
                        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
                    try RebaseTodo.validate(lines)
                    self.rebasePlan = RebasePlan(base: base, head: head, rows: [], mergeTodo: lines)
                    return
                }
                let history = try await repository.commands.text(["log", "--reverse", "--format=%H%x00%s", range])
                let rows = history.split(separator: "\n").compactMap { row -> RebaseRow? in
                    let pair = row.components(separatedBy: "\0")
                    guard pair.count == 2 else { return nil }
                    return RebaseRow(id: pair[0], subject: pair[1])
                }
                guard !rows.isEmpty else { throw GitError(localized: "В диапазоне нет коммитов.") }
                self.rebasePlan = RebasePlan(base: base, head: head, rows: rows)
            }
        }
    }

    func startRebase(_ plan: RebasePlan) {
        guard let repository, let editor = editorCommand else {
            notice = Notice(title: "Интерактивный rebase", message: "Запустите приложение, собранное Scripts/build-app.sh.")
            return
        }
        let git = Self.shellQuote(repository.commands.executable.path)
        let todo = plan.mergeTodo?.joined(separator: "\n") ?? plan.rows.map { row in
            if row.action == "reword" {
                let encoded = Data(row.message.utf8).base64EncodedString()
                return "pick \(row.id)\nexec \(editor) --amend \(git) \(Self.shellQuote(encoded))"
            }
            return "\(row.action) \(row.id)"
        }.joined(separator: "\n")
        let mergeOptions = plan.mergeTodo == nil ? [] : ["--rebase-merges", "--no-update-refs"]
        let args = ["rebase", "--interactive", "--reschedule-failed-exec"] + mergeOptions
            + (plan.base.map { [$0] } ?? ["--root"])
        perform("Интерактивный rebase") {
            if let lines = plan.mergeTodo { try RebaseTodo.validate(lines) }
            guard try await repository.commands.verifyRevision("HEAD") == plan.head else {
                throw GitError(localized: "HEAD изменился после подготовки плана. Сформируйте план заново.")
            }
            _ = try await self.record(repository, args, environment: [
                "GIT_SEQUENCE_EDITOR": editor, "MAC_GIT_EDITOR_TEXT": todo, "GIT_EDITOR": "true"
            ])
        }
    }

    func revisionCommand(_ title: String, prefix: [String], ref: String?) {
        guard let repository, let ref else { return }
        perform(title) {
            let object = try await repository.commands.verifyRevision(ref)
            _ = try await self.record(repository, prefix + [object])
        }
    }

    func reset(_ revision: String, mode: String) {
        prompt = Prompt("Сбросить текущую ветку", language.format("Ревизия %@  ·  %@", String(revision.prefix(12)), mode),
                        label: "Сбросить", destructive: true) { _ in
            self.revisionCommand("Сброс ветки", prefix: ["reset", mode], ref: revision)
        }
    }

    func continueOperation(_ operation: InProgress, action: String) {
        let args: [String]
        if operation == .bisect { args = ["bisect", action] }
        else { args = [operation.rawValue, "--" + action] }
        if action == "abort" || action == "skip" {
            confirm("Прервать или пропустить операцию", detail: args.joined(separator: " "), label: "Подтвердить", args: args)
        } else {
            run("Операция Git", args, environment: ["GIT_EDITOR": "true"])
        }
    }

    func stash() {
        prompt = Prompt("Отложить изменения", "В отложение войдут отслеживаемые и новые файлы.", label: "Отложить",
                        fields: [.init("message", "Описание", required: false)]) { fields in
            let message = fields["message"]?.nonEmpty.map { ["-m", $0] } ?? []
            self.run("Сохранение отложения", ["stash", "push", "--include-untracked"] + message)
        }
    }

    func addRemote() {
        prompt = Prompt("Добавить удалённый репозиторий", "Укажите имя и адрес для Git.", label: "Добавить",
                        fields: [.init("name", "Имя", value: status?.remotes.isEmpty == true ? "origin" : ""),
                                 .init("url", "Адрес", placeholder: "https://… или git@…")]) { fields in
            guard let name = fields["name"], let url = fields["url"] else { return }
            self.run("Добавление remote", ["remote", "add", "--", name, url])
        }
    }

    func editRemote(_ remote: GitRemote, push: Bool) {
        prompt = Prompt(push ? "Адрес для Push" : "Адрес для Fetch", remote.name, label: "Сохранить",
                        fields: [.init("url", "Адрес", value: push ? remote.pushURL : remote.fetchURL)]) { fields in
            guard let url = fields["url"] else { return }
            self.run("Изменение адреса", ["remote", "set-url"] + (push ? ["--push"] : []) + ["--", remote.name, url])
        }
    }

    func pullOptions(rebase: Bool) {
        prompt = Prompt("Получить и интегрировать", rebase ? "Локальные коммиты будут перенесены поверх удалённой ветки." :
                            "Git выполнит слияние, если историю нельзя обновить через fast-forward.", label: "Pull",
                        fields: [.init("remote", "Удалённый репозиторий", value: status?.remotes.first?.name ?? ""),
                                 .init("branch", "Ветка", required: false)]) { fields in
            guard let remote = fields["remote"] else { return }
            let branch = fields["branch"]?.nonEmpty.map { [$0] } ?? []
            self.run("Получение изменений", ["pull", rebase ? "--rebase" : "--no-rebase", "--", remote] + branch)
        }
    }

    func pushOptions(force: Bool = false) {
        let label = force ? "Force-with-lease" : "Push"
        prompt = Prompt("Отправить изменения", force ? "История на сервере может измениться. Git проверит актуальность удалённой ссылки." :
                            "Укажите удалённый репозиторий и ветку для текущего HEAD.", label: label,
                        destructive: force, fields: [
                            .init("remote", "Удалённый репозиторий", value: status?.remotes.first?.name ?? ""),
                            .init("branch", "Ветка", value: status?.branch ?? "")
                        ]) { fields in
            guard let remote = fields["remote"], let branch = fields["branch"] else { return }
            self.run("Отправка изменений", ["push", force ? "--force-with-lease" : "--set-upstream",
                                           "--", remote, "HEAD:refs/heads/" + branch])
        }
    }

    func addWorktree() {
        prompt = Prompt("Добавить рабочее дерево", "Укажите абсолютный путь. Новую ветку можно создать от выбранной ревизии.",
                        label: "Добавить", fields: [.init("path", "Путь", placeholder: "/Users/…"),
                                                    .init("ref", "Ревизия или существующая ветка", value: "HEAD"),
                                                    .init("branch", "Новая ветка", required: false)]) { fields in
            guard let path = fields["path"], let ref = fields["ref"] else { return }
            let options = fields["branch"]?.nonEmpty.map { ["-b", $0] } ?? []
            self.run("Добавление рабочего дерева", ["worktree", "add"] + options + ["--", path, ref])
        }
    }

    func addSubmodule() {
        prompt = Prompt("Добавить подмодуль", "Укажите адрес и путь относительно рабочего дерева.", label: "Добавить",
                        fields: [.init("url", "Адрес"), .init("path", "Путь"),
                                 .init("branch", "Ветка", required: false)]) { fields in
            guard let url = fields["url"], let path = fields["path"] else { return }
            let options = fields["branch"]?.nonEmpty.map { ["-b", $0] } ?? []
            self.run("Добавление подмодуля", ["submodule", "add"] + options + ["--", url, path])
        }
    }

    func editNote(_ revision: String) {
        guard let repository else { return }
        perform("Заметка", refresh: false) {
            let result = try await repository.commands.run(["notes", "show", revision], accepting: [0, 1])
            self.prompt = Prompt("Заметка к коммиту", String(revision.prefix(12)), label: "Сохранить",
                                 fields: [.init("note", "Заметка", value: result.output.removingFinalNewline,
                                                required: false, multiline: true)]) { fields in
                let args = fields["note"]?.nonEmpty.map { ["notes", "add", "-f", "-m", $0, revision] }
                    ?? ["notes", "remove", "--ignore-missing", revision]
                self.run("Сохранение заметки", args)
            }
        }
    }

    func exportPatch(_ revision: String) {
        guard let repository, let target = saveFile(String(revision.prefix(8)) + ".patch") else { return }
        perform("Экспорт патча", refresh: false) {
            let result = try await repository.commands.run(["format-patch", "-1", "--stdout", "--binary", revision])
            guard !result.data.isEmpty else { throw GitError(localized: "Для выбранной ревизии нет патча. Для слияния выберите сравнение с конкретным родителем.") }
            try result.data.write(to: target, options: .atomic)
        }
    }

    func exportPatchRange() {
        guard let repository else { return }
        prompt = Prompt("Создать серию патчей", "Будут сохранены коммиты после базовой ревизии до конечной.",
                        label: "Выбрать файл", fields: [.init("base", "Базовая ревизия"),
                                                       .init("end", "Конечная ревизия", value: "HEAD")]) { fields in
            guard let base = fields["base"], let end = fields["end"], let target = self.saveFile("series.patch") else { return }
            self.perform("Экспорт серии патчей", refresh: false) {
                let first = try await repository.commands.verifyRevision(base)
                let last = try await repository.commands.verifyRevision(end)
                let result = try await repository.commands.run(["format-patch", "--stdout", "--binary", first + ".." + last])
                guard !result.data.isEmpty else { throw GitError(localized: "В диапазоне нет коммитов для экспорта.") }
                try result.data.write(to: target, options: .atomic)
            }
        }
    }

    func applyPatch(mail: Bool) {
        guard let url = pickFile("Выбрать патч") else { return }
        if mail { run("Импорт коммитов из патча", ["am", "--3way", "--", url.path]) }
        else { run("Применение патча", ["apply", "--", url.path]) }
    }

    func config() {
        prompt = Prompt("Настройка Git", "Пустое значение удалит параметр из конфигурации репозитория.", label: "Сохранить",
                        fields: [.init("key", "Ключ", placeholder: "user.name"),
                                 .init("value", "Значение", required: false)]) { fields in
            guard let key = fields["key"] else { return }
            if let value = fields["value"]?.nonEmpty {
                self.run("Настройка Git", ["config", "--local", "--", key, value])
            } else {
                self.confirm("Удалить параметр", detail: key, args: ["config", "--local", "--unset-all", "--", key])
            }
        }
    }

    func openGitHub(pullRequests: Bool) {
        guard var components = githubComponents() else { return }
        if pullRequests { components.path += "/pulls" }
        if let url = components.url { dependencies.desktop.openURL(url) }
    }

    var editorPath: String? {
        let candidates = [Bundle.main.executableURL?.deletingLastPathComponent().appending(path: "GitEditor"),
                          Bundle.main.url(forAuxiliaryExecutable: "GitEditor")]
        return candidates.compactMap { $0?.path }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    var editorCommand: String? { editorPath.map(Self.shellQuote) }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
