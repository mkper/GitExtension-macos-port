import AppKit
import SwiftUI

struct WorkspaceCommands: Commands {
    let language: InterfaceLanguage
    @AppStorage("navigationShortcuts") private var navigationShortcuts = NavigationShortcuts.command
    @FocusedValue(\.workspace) private var workspace

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button(language.text("Открыть репозиторий…")) { workspace?.openFolder() }
                .keyboardShortcut("o")
                .disabled(workspace?.busy != nil || workspace == nil)
            Button(language.text("Клонировать…")) { workspace?.clone() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(workspace?.busy != nil || workspace == nil)
            Button(language.text("Создать репозиторий…")) { workspace?.initialize() }
                .disabled(workspace?.busy != nil || workspace == nil)
            Button(language.text("Закрыть репозиторий")) { workspace?.close() }
                .disabled(workspace?.repository == nil || workspace?.busy != nil)
        }

        CommandMenu(language.text("Репозиторий")) {
            if let workspace {
                Button(language.text("Обновить")) { workspace.refresh() }
                    .keyboardShortcut("r")
                Divider()
                Button(language.text("История")) { workspace.select(.history) }.keyboardShortcut(navigationShortcuts.shortcut("1"))
                Button(language.text("Изменения")) { workspace.select(.working) }.keyboardShortcut(navigationShortcuts.shortcut("2"))
                Button(language.text("Консоль Git")) { workspace.select(.console) }.keyboardShortcut(navigationShortcuts.shortcut("3"))
                Divider()
                Button("Fetch") { workspace.run("Fetch", ["fetch", "--all", "--prune"]) }
                Button("Pull (fast-forward)") { workspace.run("Pull", ["pull", "--ff-only"]) }
                Button("Push") { workspace.run("Push", ["push"]) }
                Divider()
                Button(language.text("Показать в Finder")) { workspace.reveal() }
                Button(language.text("Открыть в Терминале")) { workspace.openTerminal() }
            }
        }
    }
}
