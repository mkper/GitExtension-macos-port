import GitCore
import SwiftUI

struct RepositoryMenu: View {
    let workspace: Workspace

    var body: some View {
        Group {
            Button("Новая ветка…") { workspace.newBranch(switchTo: true) }
            Button("Ветка без истории…") { workspace.orphanBranch() }
            Button("Новый тег…") { workspace.tag() }
            Divider()
            Menu("Слияние") {
                Button("Обычное…") { workspace.merge() }
                Button("Только fast-forward…") { workspace.merge(mode: "--ff-only") }
                Button("Всегда создавать merge-коммит…") { workspace.merge(mode: "--no-ff") }
                Button("Объединить в один коммит…") { workspace.merge(mode: "--squash") }
            }
            Menu("Rebase") {
                Button("На другую базу…") { workspace.rebase() }
                Button("На новую ветку (--onto)…") { workspace.rebase(onto: true) }
                Button("Сохранить слияния…") { workspace.rebase(preserveMerges: true) }
                Button("Интерактивный…") { workspace.prepareRebase() }
                Button("С autosquash…") { workspace.rebase(autosquash: true) }
            }
            Button("Отложить изменения…") { workspace.stash() }
            Menu("Патчи") {
                Button("Применить к рабочему дереву…") { workspace.applyPatch(mail: false) }
                Button("Импортировать патч как коммит…") { workspace.applyPatch(mail: true) }
                Button("Сохранить рабочий diff…") { exportWorkingDiff() }
                Button("Сохранить серию коммитов…") { workspace.exportPatchRange() }
            }
        }
        .disabled(workspace.status?.isBare == true)
        Divider()
        Menu("Обслуживание") {
            Button("Проверить объекты") { workspace.showResult("Проверка объектов", ["fsck", "--full"]) }
            Button("Найти недостижимые объекты") {
                workspace.showResult("Поиск недостижимых объектов", ["fsck", "--full", "--no-reflogs", "--unreachable"])
            }
            Button("Сжать базу объектов") { workspace.run("Оптимизация репозитория", ["gc"]) }
            Button("Показать размер базы") { workspace.showResult("Размер базы", ["count-objects", "-vH"]) }
            Button("Показать конфигурацию") { workspace.showResult("Конфигурация", ["config", "--list", "--show-origin"]) }
            Button("Изменить параметр Git…") { workspace.config() }
            Button("Настроить Связку ключей…") { workspace.setKeychainHelper() }
            Button("Создать ключ SSH…") { workspace.showsSSH = true }
            Button("Добавить правило .mailmap…") { workspace.editMailmap() }
                .disabled(workspace.status?.isBare == true)
        }
        Menu("GitHub") {
            Button("Открыть репозиторий") { workspace.openGitHub(pullRequests: false) }
            Button("Pull requests в приложении") { workspace.select(.github) }
            Button("Pull requests в браузере") { workspace.openGitHub(pullRequests: true) }
            Button("Сравнить ветки в браузере…") { workspace.compareOnGitHub() }
        }
        Menu("Внешние инструменты") {
            ForEach(workspace.localTools) { tool in Button(tool.title) { workspace.launchTool(tool) } }
            Button("Визуализация Gource…") { workspace.launchGource() }
            Button("Настроить инструменты…") { workspace.showsLocalTools = true }
        }
        Menu("Gerrit") {
            Button("Отправить на ревью…") { workspace.gerritPush() }
            Button("Открыть набор изменений…") { workspace.gerritReview() }
        }
        Divider()
        Button("Открыть в IDE") { workspace.openInIDE() }
        Button("Выбрать IDE…") { workspace.chooseIDE() }
        Button("Показать в Finder") { workspace.reveal() }
        Button("Открыть в Терминале") { workspace.openTerminal() }
    }

    private func exportWorkingDiff() {
        guard let repository = workspace.repository, let file = workspace.saveFile("changes.patch") else { return }
        workspace.perform("Экспорт патча", refresh: false) {
            let result = try await repository.commands.run(["diff", "--binary", "--no-ext-diff", "HEAD", "--"])
            try result.data.write(to: file, options: .atomic)
        }
    }
}

#if DEBUG
#Preview {
    Menu("Репозиторий") { RepositoryMenu(workspace: PreviewFixtures.workspace()) }.padding()
}
#endif
