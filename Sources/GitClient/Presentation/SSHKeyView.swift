import Foundation
import GitCore
import SwiftUI

struct SSHKeyView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    @State private var comment = ""
    @State private var passphrase = ""
    @State private var confirmation = ""
    @State private var output: URL?
    @State private var failure = ""
    @State private var generating = false
    @State private var publicKey: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ключ SSH · Ed25519").font(.title2.bold())
            if let publicKey {
                Text("Ключ создан. Для удалённого Git-сервера используется открытая часть.")
                    .foregroundStyle(.secondary)
                Text(publicKey).font(.caption.monospaced()).textSelection(.enabled)
                HStack {
                    Button("Копировать открытый ключ") { workspace.copy(publicKey) }
                    Spacer()
                    Button("Готово") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            } else {
                TextField("Комментарий к ключу", text: $comment).textFieldStyle(.roundedBorder)
                SecureField("Пароль для защиты ключа", text: $passphrase).textFieldStyle(.roundedBorder)
                SecureField("Повторите пароль", text: $confirmation).textFieldStyle(.roundedBorder)
                HStack {
                    Text(output?.path ?? "Файл ключа ещё не выбран")
                        .font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Выбрать файл…") { output = workspace.saveFile("id_ed25519") }
                }
                if !failure.isEmpty { Text(language.text(failure)).foregroundStyle(.red).textSelection(.enabled) }
                HStack {
                    Spacer()
                    Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Создать ключ") { Task { await generate() } }.buttonStyle(.borderedProminent)
                        .disabled(output == nil || passphrase.isEmpty || passphrase != confirmation)
                }
            }
        }
        .padding(22).frame(width: 500)
        .disabled(generating)
        .interactiveDismissDisabled(generating)
    }

    private func generate() async {
        guard let output, let helper = workspace.editorPath else {
            failure = "Не найден вспомогательный исполняемый файл. Запустите собранное приложение."
            return
        }
        generating = true
        defer { generating = false }
        do {
            publicKey = try await SSHKeyGenerator.makeKey(output, helper: helper, passphrase: passphrase, comment: comment)
            passphrase = ""
            confirmation = ""
        } catch { failure = language.message(error) }
    }

}

#if DEBUG
#Preview {
    SSHKeyView(workspace: PreviewFixtures.workspace())
}
#endif
