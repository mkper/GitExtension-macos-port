import GitCore
import SwiftUI

struct WorkingView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    @State private var selected: WorkingSelection?
    @State private var query = ""
    @State private var diff = ""
    @State private var message = ""
    @State private var amend = false
    @State private var signOff = false
    @State private var sign = false
    @State private var ignoreSpace = false
    @State private var conflictVersion = "Diff"
    @State private var editingConflict: Change?

    private var blocksCommit: Bool {
        switch workspace.status?.operation {
        case .rebase, .apply, .cherryPick, .revert: true
        default: false
        }
    }

    private var all: [Change] { workspace.status?.changes ?? [] }
    private var working: [Change] { all.filter { $0.isUnstaged && !$0.isConflict } }
    private var staged: [Change] { all.filter(\.isStaged) }
    private var conflicts: [Change] { all.filter(\.isConflict) }

    private var file: Change? {
        guard let selected else { return nil }
        return all.first { $0.path == selected.path && (selected.staged ? $0.isStaged : $0.isUnstaged) }
    }

    var body: some View {
        if workspace.status?.isBare == true {
            ContentUnavailableView("Нет рабочего дерева", systemImage: "folder")
        } else {
            VStack(spacing: 0) {
                summary
                Divider()
                PersistedSplit(axis: .horizontal, fraction: workspace.split("working.files", default: 0.28),
                               initial: 0.28, primaryMinimum: 175, secondaryMinimum: 290,
                               accessibilityID: "working.files.split") {
                    fileList
                } secondary: {
                    PersistedSplit(axis: .vertical, fraction: workspace.split("working.message", default: 0.65),
                                   initial: 0.65, primaryMinimum: 180, secondaryMinimum: 130,
                                   accessibilityID: "working.message.split") {
                        editor
                    } secondary: {
                        commitForm
                    }
                }
            }
            .sheet(item: $editingConflict) { change in
                if let repository = workspace.repository {
                    ConflictEditor(workspace: workspace, repository: repository, change: change)
                        .environment(\.locale, locale)
                }
            }
            .onChange(of: workspace.statusRevision, initial: true) { _, _ in selectDefault() }
            .onChange(of: selected) { _, _ in conflictVersion = "Diff" }
            .task(id: [selected?.path ?? "", String(selected?.staged ?? false), String(workspace.statusRevision),
                       conflictVersion, String(ignoreSpace)]) {
                await loadDiff()
            }
            .task(id: amend) {
                guard amend, message.isEmpty, let git = workspace.repository?.commands else { return }
                if let text = try? await git.text(["log", "-1", "--format=%B"]), !Task.isCancelled, message.isEmpty {
                    message = text.trimmingCharacters(in: .newlines)
                }
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 15) {
            Label("\(working.count) в рабочем дереве", systemImage: "doc.text")
            Label("\(staged.count) в индексе", systemImage: "checkmark.square")
                .foregroundStyle(staged.isEmpty ? Color.secondary : Color.accentColor)
            if !conflicts.isEmpty {
                Label("Конфликты: \(conflicts.count)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            Spacer()
            Button(".gitignore…") { workspace.ignore() }
                .accessibilityIdentifier("working.ignore")
                .disabled(workspace.busy != nil)
            Button("Всё в индекс") { workspace.stage(working, true) }
                .disabled(working.isEmpty || workspace.busy != nil)
            Button("Убрать всё из индекса") { workspace.stage(staged, false) }
                .disabled(staged.isEmpty || workspace.busy != nil)
        }
        .font(.callout)
        .buttonStyle(.bordered)
        .padding(.horizontal, 15)
        .frame(height: 45)
    }

    private var fileList: some View {
        VStack(spacing: 0) {
            TextField("Фильтр по имени файла", text: $query)
                .textFieldStyle(.roundedBorder).padding(8)
            List(selection: $selected) {
                if !conflicts.isEmpty {
                    Section("Конфликты") {
                        ForEach(filtered(conflicts)) { change in fileRow(change, isStaged: false) }
                    }
                }
                Section("Рабочее дерево") {
                    ForEach(filtered(working)) { change in fileRow(change, isStaged: false) }
                }
                Section("Индекс") {
                    ForEach(filtered(staged)) { change in fileRow(change, isStaged: true) }
                }
            }
            .listStyle(.plain)
        }
    }

    private func filtered(_ changes: [Change]) -> [Change] {
        query.isEmpty ? changes : changes.filter { $0.path.localizedStandardContains(query) }
    }

    private func fileRow(_ change: Change, isStaged: Bool) -> some View {
        HStack(spacing: 7) {
            ChangeMark(status: change.isConflict ? "U" : String(isStaged ? change.index : change.working))
            Text(change.path).lineLimit(1).truncationMode(.middle)
                .help(change.originalPath.map { $0 + " → " + change.path } ?? change.path)
            Spacer(minLength: 0)
            Button {
                if change.isConflict { editingConflict = change }
                else { workspace.stage([change], !isStaged) }
            } label: {
                Image(systemName: change.isConflict ? "square.and.pencil" : isStaged ? "minus.circle" : "plus.circle")
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .accessibilityIdentifier("working.stage." + change.path)
            .help(change.isConflict ? "Разрешить конфликт" : isStaged ? "Убрать из индекса" : "Добавить в индекс")
            .disabled(workspace.busy != nil)
        }
        .font(.callout)
        .tag(WorkingSelection(path: change.path, staged: isStaged))
        .contextMenu {
            if change.isConflict {
                Button("Разрешить конфликт…") { editingConflict = change }
            } else {
                Button(isStaged ? "Убрать из индекса" : "Добавить в индекс") { workspace.stage([change], !isStaged) }
                if !isStaged {
                    Button("Отменить изменение…", role: .destructive) { discard(change) }
                }
            }
            Button("Добавить в .gitignore…") { workspace.ignore(change.path) }
            if !change.isUntracked {
                Button("История и blame…") { workspace.fileInspection = .init(revision: "HEAD", path: change.path) }
            }
            Button("Копировать путь") { workspace.copy(change.path) }
        }
    }

    @ViewBuilder private var editor: some View {
        if let file, let selected {
            VStack(spacing: 0) {
                diffToolbar(file: file, selected: selected)
                Divider()
                if conflictVersion == "Diff" {
                    diffBody(file: file, staged: selected.staged)
                } else {
                    PlainCode(text: diff)
                }
            }
        } else {
            ContentUnavailableView(all.isEmpty ? "Нет изменений" : "Выберите файл", systemImage: "doc.text.magnifyingglass")
        }
    }

    private func diffToolbar(file: Change, selected: WorkingSelection) -> some View {
        HStack {
            ChangeMark(status: file.isConflict ? "U" : String(selected.staged ? file.index : file.working))
            Text(file.path).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
            Spacer()
            if file.isConflict {
                let labels = ConflictLabels(context: workspace.repository?.conflictContext() ?? .other)
                Button("Разрешить конфликт…") { editingConflict = file }
                    .accessibilityIdentifier("working.resolve")
                    .buttonStyle(.borderedProminent)
                    .disabled(workspace.busy != nil)
                Button {
                    workspace.run("Внешний редактор конфликта", ["mergetool", "--no-prompt", "--", file.path])
                } label: {
                    Image(systemName: "arrow.up.forward.app")
                }
                .help("Открыть в редакторе Git mergetool")
                .accessibilityLabel("Внешний редактор конфликта")
                .disabled(workspace.busy != nil)
                Picker("Версия", selection: $conflictVersion) {
                    Text("Diff").tag("Diff")
                    ForEach(ConflictStage.allCases, id: \.self) { stage in
                        Text(LocalizedStringKey(labels.title(stage))).tag(String(stage.rawValue))
                    }
                }
                .labelsHidden().frame(maxWidth: 200)
            } else {
                Toggle("Игнорировать пробелы", isOn: $ignoreSpace).toggleStyle(.checkbox)
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(.bar)
    }

    @ViewBuilder private func diffBody(file: Change, staged: Bool) -> some View {
        if selectable(file) {
            DiffView(text: diff, selectionAction: { hunk, lines in
                partialStage(hunk, lines)
            }, actionTitle: staged ? "Из индекса" : "В индекс")
        } else {
            DiffView(text: diff)
        }
    }

    private var commitForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Сообщение коммита").font(.callout.weight(.semibold))
            TextEditor(text: $message)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.27), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
                .accessibilityLabel("Сообщение коммита")
                .accessibilityIdentifier("working.message")
            HStack(spacing: 14) {
                Toggle("Amend", isOn: $amend).disabled(workspace.status?.hasHead != true)
                Toggle("Sign-off", isOn: $signOff)
                Toggle("Подписать", isOn: $sign)
                Spacer()
                Button(amend ? "Изменить коммит" : "Создать коммит") { commit() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .accessibilityIdentifier("working.commit")
                    .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              (!amend && staged.isEmpty) || !conflicts.isEmpty || blocksCommit || workspace.busy != nil)
            }
            .controlSize(.small)
        }
        .padding(12)
    }

    private func selectDefault() {
        if file != nil { return }
        if let value = conflicts.first ?? working.first {
            selected = WorkingSelection(path: value.path, staged: false)
        } else {
            selected = staged.first.map { WorkingSelection(path: $0.path, staged: true) }
        }
    }

    private func loadDiff() async {
        diff = ""
        guard let repository = workspace.repository, let file, let selected else { return }
        do {
            let output = if conflictVersion != "Diff" {
                try await repository.commands.text(["show", ":\(conflictVersion):\(file.path)"])
            } else {
                try await repository.workingDiff(file, staged: selected.staged, ignoreSpace: ignoreSpace)
            }
            if !Task.isCancelled { diff = output }
        } catch { if !Task.isCancelled { diff = language.message(error) } }
    }

    private func selectable(_ file: Change) -> Bool {
        !file.isConflict && !file.isUntracked && !ignoreSpace && workspace.busy == nil
    }

    private func partialStage(_ hunk: Int, _ lines: Set<Int>?) {
        guard let repository = workspace.repository, let selected else { return }
        let patch = diff
        workspace.perform(selected.staged ? "Удаление строк из индекса" : "Добавление строк в индекс") {
            try await repository.applySelection(patch, hunk: hunk, lines: lines, unstage: selected.staged)
        }
    }

    private func discard(_ change: Change) {
        let args = change.isUntracked ? ["clean", "-f", "--", change.path] : ["restore", "--worktree", "--", change.path]
        workspace.confirm("Отменить изменение файла", detail: change.path, label: "Отменить изменение", args: args)
    }

    private func commit() {
        guard let repository = workspace.repository else { return }
        var args = ["commit", "-m", message]
        if amend { args.append("--amend") }
        if signOff { args.append("--signoff") }
        if sign { args.append("-S") }
        workspace.perform(amend ? "Изменение коммита" : "Создание коммита") {
            _ = try await workspace.record(repository, args)
            message = ""
            amend = false
        }
    }
}

#if DEBUG
#Preview {
    WorkingView(workspace: PreviewFixtures.workspace(page: .working)).frame(width: 930, height: 690)
}
#endif
