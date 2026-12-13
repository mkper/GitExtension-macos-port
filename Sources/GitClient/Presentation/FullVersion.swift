import GitCore
import SwiftUI

struct FullVersion: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let repository: any RepositoryAccess
    let conflict: ConflictFile
    let stage: ConflictStage
    let title: String
    let onTake: () -> Void
    @State private var text: String?
    @State private var missing = "Загрузка…"

    var body: some View {
        SourcePane(title: title, text: text, missing: missing) {
            if stage != .ancestor {
                let deleted = conflict.versions[stage] == nil
                Button(LocalizedStringKey(deleted ? "Взять удаление" : "Взять файл")) { onTake() }
                    .buttonStyle(.bordered)
            }
        }
        .task {
            guard let version = conflict.versions[stage] else { missing = "Файла в этой версии нет"; return }
            if version.mode == "160000" {
                missing = language.format("Подмодуль · %@", String(version.object.prefix(12)))
                return
            }
            do {
                let result = try await repository.conflictVersion(stage, in: conflict)
                if !Task.isCancelled {
                    text = result
                    missing = "Текстовый просмотр недоступен."
                }
            } catch { if !Task.isCancelled { missing = language.message(error) } }
        }
    }
}

#if DEBUG
#Preview {
    FullVersion(repository: PreviewFixtures.repository, conflict: PreviewRepository.conflict, stage: .current, title: "Текущая версия") {}.frame(width: 620, height: 370)
}
#endif
