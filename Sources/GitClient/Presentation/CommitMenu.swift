import GitCore
import SwiftUI

struct CommitMenu: View {
    let workspace: Workspace
    let commit: Commit

    var body: some View {
        Button("Копировать хеш") { workspace.copy(commit.id) }
        Button("Выбрать базой сравнения") { workspace.comparisonBase = commit.id }
        if workspace.comparisonBase != nil {
            Button("Снять сравнение") { workspace.comparisonBase = nil }
        }
        Divider()
        Button("Новая ветка…") { workspace.newBranch(from: commit.id) }
        Button("Новый тег…") { workspace.tag(commit.id) }
        Button("Редактировать заметку…") { workspace.editNote(commit.id) }
        Button("Сохранить патч…") { workspace.exportPatch(commit.id) }
        Menu("Изменить историю") {
            Button("Перейти сюда (detached HEAD)") { workspace.run("Переключение", ["switch", "--detach", commit.id]) }
            if commit.parents.count <= 1 {
                Button("Cherry-pick") { workspace.run("Cherry-pick", ["cherry-pick", commit.id]) }
                Button("Revert") { workspace.run("Revert", ["revert", "--no-edit", commit.id]) }
            } else {
                ForEach(Array(commit.parents.enumerated()), id: \.offset) { index, _ in
                    Button("Cherry-pick с родителем \(index + 1)") {
                        workspace.run("Cherry-pick", ["cherry-pick", "-m", "\(index + 1)", commit.id])
                    }
                    Button("Revert с родителем \(index + 1)") {
                        workspace.run("Revert", ["revert", "--no-edit", "-m", "\(index + 1)", commit.id])
                    }
                }
            }
            Divider()
            Button("Интерактивный rebase после коммита…") { workspace.prepareRebase(commit.id) }
            Button("Сбросить ветку (soft)…") { workspace.reset(commit.id, mode: "--soft") }
            Button("Сбросить ветку (mixed)…") { workspace.reset(commit.id, mode: "--mixed") }
            Button("Сбросить ветку (hard)…", role: .destructive) { workspace.reset(commit.id, mode: "--hard") }
        }
        .disabled(workspace.status?.isBare == true)
        Menu("Bisect") {
            Button("Начать с текущим HEAD как плохим") {
                workspace.run("Начало bisect", ["bisect", "start", "HEAD", commit.id])
            }
            Button("Отметить хорошим") { workspace.run("Bisect good", ["bisect", "good", commit.id]) }
            Button("Отметить плохим") { workspace.run("Bisect bad", ["bisect", "bad", commit.id]) }
            Button("Пропустить") { workspace.run("Bisect skip", ["bisect", "skip", commit.id]) }
        }
        .disabled(workspace.status?.isBare == true)
    }
}

#if DEBUG
#Preview {
    Menu("Коммит") { CommitMenu(workspace: PreviewFixtures.workspace(), commit: PreviewRepository.commit) }.padding()
}
#endif
