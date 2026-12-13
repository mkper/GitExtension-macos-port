import AppKit
import Foundation
import GitCore
import SwiftUI

struct LocalToolsView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    @State var tools: [LocalTool]
    @State private var selected: UUID?
    @State private var error = ""

    private var index: Int? { tools.firstIndex { $0.id == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Внешние инструменты").font(.title2.bold())
            HSplitView {
                VStack {
                    List(tools, selection: $selected) { tool in
                        Label(tool.title.nonEmpty ?? language.text("Без имени"), systemImage: "terminal").tag(tool.id)
                    }
                    HStack {
                        Button("Добавить…") {
                            if let file = workspace.pickFile("Выбрать исполняемый файл") {
                                let tool = LocalTool(title: file.lastPathComponent, executable: file.path, arguments: "")
                                tools.append(tool)
                                selected = tool.id
                            }
                        }
                        Button("Удалить") {
                            if let index {
                                tools.remove(at: index)
                                selected = nil
                            }
                        }
                        .disabled(index == nil)
                    }
                }
                .frame(minWidth: 180, idealWidth: 200)
                if let index {
                    Form {
                        TextField("Название", text: $tools[index].title)
                        TextField("Исполняемый файл", text: $tools[index].executable)
                        TextField("Аргументы", text: $tools[index].arguments)
                        Toggle("Доступен для сборки подмодулей", isOn: $tools[index].availableForSubmodules)
                        Text("Инструменты запускаются из выбранного рабочего дерева. При сборке рабочей папкой становится подмодуль.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .formStyle(.grouped)
                } else {
                    ContentUnavailableView("Выберите инструмент", systemImage: "terminal")
                }
            }
            .frame(height: 235)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Сохранить") { save() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 675)
    }

    private func save() {
        do {
            for tool in tools {
                guard !tool.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, tool.executable.hasPrefix("/") else {
                    throw GitError(localized: "Укажите имя и абсолютный путь для каждого инструмента.")
                }
                _ = try workspace.argumentVector(tool.arguments, removeGitPrefix: false)
            }
            workspace.localTools = tools
            dismiss()
        } catch { self.error = language.message(error) }
    }
}

#if DEBUG
#Preview {
    LocalToolsView(workspace: PreviewFixtures.workspace(), tools: [])
}
#endif
