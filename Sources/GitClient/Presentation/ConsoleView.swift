import GitCore
import SwiftUI

struct ConsoleView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    @State private var command = ""
    @State private var selection: UUID?
    private var selected: CommandEntry? {
        workspace.entries.first { $0.id == selection } ?? workspace.entries.first
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("git").font(.body.monospaced()).foregroundStyle(Color.accentColor)
                TextField("status", text: $command).font(.body.monospaced()).onSubmit { run() }
                    .accessibilityIdentifier("console.command")
                Button("Выполнить") { run() }.buttonStyle(.borderedProminent)
                    .disabled(command.isEmpty || workspace.busy != nil)
                Button("Очистить журнал") { workspace.entries.removeAll() }
                    .disabled(workspace.entries.isEmpty || workspace.busy != nil)
            }
            .padding(12)
            Divider()
            HSplitView {
                List(workspace.entries, selection: $selection) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(entry.args.joined(separator: " "), systemImage: entry.failed ? "xmark.circle" : "chevron.right")
                            .font(.caption.monospaced()).lineLimit(1)
                            .foregroundStyle(entry.failed ? Color.red : Color.primary)
                        Text(entry.date, format: .dateTime.hour().minute().second()).font(.caption2).foregroundStyle(.secondary)
                    }
                    .tag(entry.id)
                    .padding(.vertical, 3)
                }
                .listStyle(.plain)
                .frame(minWidth: 190, idealWidth: 260, maxWidth: 440)
                if let entry = selected {
                    PlainCode(text: (entry.isGit ? "$ git " : "$ ") + entry.args.joined(separator: " ") + "\n\n" + entry.output)
                } else {
                    ContentUnavailableView("Журнал пуст", systemImage: "terminal")
                }
            }
        }
        .onChange(of: workspace.entries.first?.id) { _, id in selection = id }
    }

    private func run() {
        guard workspace.busy == nil else { return }
        do {
            let args = try workspace.argumentVector(command)
            guard !args.isEmpty else { return }
            workspace.run("Команда Git", args)
            command = ""
        } catch {
            workspace.notice = Notice(title: "Синтаксис команды", message: language.message(error))
        }
    }
}

#if DEBUG
#Preview {
    ConsoleView(workspace: PreviewFixtures.workspace(page: .console)).frame(width: 820, height: 480)
}
#endif
