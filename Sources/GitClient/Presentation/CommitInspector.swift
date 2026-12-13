import AppKit
import GitCore
import SwiftUI

struct CommitInspector: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    let repository: any RepositoryAccess
    let commit: Commit
    @State private var detail: CommitDetail?
    private var tab: String {
        let tab = workspace.layout.inspectorTab
        return tab == "Сборка" && workspace.commitCheckProject == nil ? "Diff" : tab
    }
    @State private var fileID: String?
    @State private var text = ""
    @State private var diff = ""
    @State private var ignoreSpace = false
    @State private var error: String?

    private var base: String? {
        workspace.comparisonBase == commit.id ? nil : workspace.comparisonBase
    }

    private var selectedFile: ChangedFile? {
        detail?.files.first { $0.id == fileID }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "circle.circle").foregroundStyle(Color.accentColor)
                Text(commit.subject.isEmpty ? language.text("(Без сообщения)") : commit.subject)
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer()
                if let base {
                    Button { workspace.comparisonBase = nil } label: {
                        Label("Сравнение с \(base.prefix(8))", systemImage: "xmark.circle")
                    }
                    .buttonStyle(.borderless)
                }
                Picker("Детали", selection: Binding(get: { tab }, set: { workspace.layout.inspectorTab = $0 })) {
                    Text("Diff").tag("Diff")
                    Text("Коммит").tag("Коммит")
                    Text("Дерево").tag("Дерево")
                    Text("Подпись").tag("Подпись")
                    if workspace.commitCheckProject != nil { Text("Сборка").tag("Сборка") }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: workspace.commitCheckProject == nil ? 252 : 310)
                Menu {
                    CommitMenu(workspace: workspace, commit: commit)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Действия с коммитом")
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(.bar)
            Divider()
            if let error {
                ContentUnavailableView("Ошибка чтения", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if tab == "Diff" {
                diffContent
            } else if tab == "Коммит" {
                messageContent
            } else if tab == "Сборка", let project = workspace.commitCheckProject {
                BuildStatusView(project: project, oid: commit.id)
            } else {
                plainContent
            }
        }
        .task(id: [commit.id, base ?? ""]) {
            detail = nil
            fileID = nil
            error = nil
            do {
                let value = try await repository.detail(commit.id, compareWith: base)
                guard !Task.isCancelled else { return }
                detail = value
                fileID = value.files.first?.id
            } catch { if !Task.isCancelled { self.error = language.message(error) } }
        }
        .task(id: [commit.id, fileID ?? "", base ?? "", String(ignoreSpace)]) {
            diff = ""
            guard let file = selectedFile else { return }
            do {
                let value = try await repository.commitDiff(commit.id, base: base, file: file, ignoreSpace: ignoreSpace)
                if !Task.isCancelled { diff = value }
            } catch { if !Task.isCancelled { diff = language.message(error) } }
        }
        .task(id: [tab, commit.id]) {
            text = ""
            guard tab == "Подпись" else { return }
            do {
                let result = try await repository.commands.run(["verify-commit", commit.id], accepting: [0, 1, 2, 128])
                if !Task.isCancelled {
                    text = result.errors.nonEmpty ?? result.output.nonEmpty ??
                        (result.status == 0 ? "Подпись подтверждена." : "У коммита нет проверяемой подписи.")
                }
            } catch { if !Task.isCancelled { text = language.message(error) } }
        }
    }

    private var diffContent: some View {
        PersistedSplit(axis: .horizontal, fraction: workspace.split("history.files", default: 0.31),
                       initial: 0.31, primaryMinimum: 140, secondaryMinimum: 210,
                       accessibilityID: "history.files.split") {
            List(detail?.files ?? [], selection: $fileID) { file in
                HStack(spacing: 6) {
                    ChangeMark(status: file.status)
                    Text(file.path).font(.caption).lineLimit(1).truncationMode(.middle)
                        .help(file.originalPath.map { $0 + " → " + file.path } ?? file.path)
                }
                .tag(file.id)
                .contextMenu {
                    Button("История и blame…") { workspace.fileInspection = .init(revision: commit.id, path: file.path) }
                    Button("Копировать путь") { workspace.copy(file.path) }
                }
            }
            .listStyle(.plain)
        } secondary: {
            VStack(spacing: 0) {
                if let file = selectedFile {
                    HStack {
                        Text(file.path).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Toggle("Игнорировать пробелы", isOn: $ignoreSpace).toggleStyle(.checkbox).controlSize(.small)
                        Button {
                            workspace.fileInspection = .init(revision: commit.id, path: file.path)
                        } label: { Image(systemName: "clock.arrow.circlepath") }
                        .buttonStyle(.borderless).help("История файла и blame")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 29)
                    Divider()
                    DiffView(text: diff)
                } else {
                    ContentUnavailableView("Нет изменённых файлов", systemImage: "doc")
                }
            }
        }
    }

    private var messageContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Автор", value: "\(commit.author) <\(commit.email)>")
                LabeledContent("Дата") { Text(commit.date, format: .dateTime) }
                LabeledContent("Коммит", value: commit.id)
                    .font(.callout.monospaced())
                ForEach(commit.parents, id: \.self) { parent in
                    LabeledContent("Родитель") {
                        Button(parent) { workspace.navigateTo(parent) }.buttonStyle(.link).monospaced()
                    }
                }
                Divider()
                Text(detail?.message ?? "").frame(maxWidth: .infinity, alignment: .leading)
            }
            .textSelection(.enabled)
            .padding(18)
            .frame(maxWidth: 780)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var plainContent: some View {
        if tab == "Дерево" {
            FileTreeView(repository: repository, revision: commit.id) { path in
                workspace.fileInspection = .init(revision: commit.id, path: path)
            }
        } else {
            PlainCode(text: text)
        }
    }
}

#if DEBUG
#Preview {
    CommitInspector(workspace: PreviewFixtures.workspace(), repository: PreviewFixtures.repository, commit: PreviewRepository.commit).frame(width: 760, height: 530)
}
#endif
