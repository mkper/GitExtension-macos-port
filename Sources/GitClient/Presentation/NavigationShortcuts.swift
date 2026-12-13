import SwiftUI

enum NavigationShortcuts: String, CaseIterable {
    case command, commandOption, disabled

    var title: LocalizedStringKey {
        switch self {
        case .command: "⌘1, ⌘2, ⌘3"
        case .commandOption: "⌥⌘1, ⌥⌘2, ⌥⌘3"
        case .disabled: "Выключены"
        }
    }

    func shortcut(_ key: KeyEquivalent) -> KeyboardShortcut? {
        switch self {
        case .command: KeyboardShortcut(key, modifiers: .command)
        case .commandOption: KeyboardShortcut(key, modifiers: [.command, .option])
        case .disabled: nil
        }
    }
}
