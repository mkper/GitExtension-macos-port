import GitCore
import SwiftUI

struct NewPullView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    let repository: GitHubRepository
    private let loadsRemoteData: Bool
    let onCreate: (GitHubPullRequest) -> Void
    @State private var title = ""
    @State private var summary = ""
    @State private var base = ""
    @State private var head: String
    @State private var draft = false
    @State private var sending = false
    @State private var failure = ""

    init(repository: GitHubRepository, head: String, loadsRemoteData: Bool = true, onCreate: @escaping (GitHubPullRequest) -> Void) {
        self.repository = repository
        self.onCreate = onCreate
        self.loadsRemoteData = loadsRemoteData
        _head = State(initialValue: head)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Новый pull request").font(.title2.bold())
            Text(repository.slug).font(.callout.monospaced()).foregroundStyle(.secondary)
            TextField("Заголовок", text: $title).textFieldStyle(.roundedBorder)
            HStack {
                TextField("Базовая ветка", text: $base)
                TextField("Ветка изменений", text: $head)
            }
            .textFieldStyle(.roundedBorder)
            TextEditor(text: $summary)
                .padding(4).frame(height: 120)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                .accessibilityLabel("Описание pull request")
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Toggle("Создать черновик", isOn: $draft)
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction).disabled(sending)
                Button("Отправить на GitHub") { Task { await send() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!loadsRemoteData || sending || [title, base, head].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
        .padding(22).frame(width: 550)
        .interactiveDismissDisabled(sending)
        .task {
            guard loadsRemoteData else { return }
            if let project = try? await GitHub(token: GitHubToken.read()).project(repository), base.isEmpty {
                base = project.defaultBranch ?? ""
            }
        }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        do {
            let result = try await GitHub(token: GitHubToken.read()).createPull(
                repository, title: title, body: summary, base: base, head: head, draft: draft
            )
            onCreate(result)
            dismiss()
        } catch { failure = language.message(error) }
    }
}

#if DEBUG
#Preview {
    NewPullView(repository: PreviewFixtures.github, head: "topic", loadsRemoteData: false) { _ in }
}
#endif
