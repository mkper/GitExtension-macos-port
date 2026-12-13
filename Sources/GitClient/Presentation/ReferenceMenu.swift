import GitCore
import SwiftUI

struct ReferenceMenu: View {
    let workspace: Workspace
    let reference: GitRef

    var body: some View {
        Button(LocalizedStringKey(reference.isRemote ? "Создать отслеживаемую ветку" : "Переключиться")) { workspace.switchReference(reference) }
            .disabled(reference.isCurrent || workspace.status?.isBare == true)
        Button("Новая ветка отсюда…") { workspace.newBranch(from: reference.id) }
        Button("Новый тег отсюда…") { workspace.tag(reference.id) }
        Button("Перейти к коммиту") { workspace.navigateTo(reference.id) }
        Divider()
        Button("Слить с текущей веткой…") { workspace.merge(reference.id) }
            .disabled(reference.isCurrent || workspace.status?.isBare == true)
        Button("Перенести текущую ветку сюда…") { workspace.rebase(reference.id) }
            .disabled(reference.isCurrent || workspace.status?.isBare == true)
        if reference.isLocal {
            Button("Переименовать…") { workspace.renameBranch(reference) }
            Button("Настроить upstream…") { workspace.setUpstream(reference) }
            Button("Удалить ветку…", role: .destructive) {
                workspace.confirm("Удалить ветку", detail: reference.name, args: ["branch", "-d", "--", reference.name])
            }
            .disabled(reference.isCurrent)
        } else if reference.isTag {
            Button("Отправить тег…") { workspace.pushTag(reference) }
                .disabled(workspace.status?.remotes.isEmpty != false)
            Button("Удалить тег…", role: .destructive) {
                workspace.confirm("Удалить тег", detail: reference.name, args: ["tag", "-d", "--", reference.name])
            }
        } else if reference.isRemote, let separator = reference.name.firstIndex(of: "/") {
            let remote = String(reference.name[..<separator])
            let branch = String(reference.name[reference.name.index(after: separator)...])
            Button("Удалить ветку на сервере…", role: .destructive) {
                workspace.confirm("Удалить удалённую ветку", detail: reference.name,
                                  args: ["push", "--delete", "--", remote, branch])
            }
        }
        Button("Копировать имя") { workspace.copy(reference.name) }
    }
}

#if DEBUG
#Preview {
    Menu("Ветка") { ReferenceMenu(workspace: PreviewFixtures.workspace(), reference: PreviewRepository.reference) }.padding()
}
#endif
