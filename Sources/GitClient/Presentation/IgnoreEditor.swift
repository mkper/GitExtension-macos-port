import GitCore
import SwiftUI

struct IgnoreEditor: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    let root: URL
    let request: IgnoreRequest
    @State private var relativePath = ""
    @State private var pattern = ""
    @State private var destination = IgnoreDestination.repository
    @State private var rules: [String] = []
    @State private var failure: String?
    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Добавить в .gitignore").font(.title2.bold())
            Text("Выберите файлы или папки в открытом репозитории. Уже отслеживаемые файлы останутся в индексе.")
                .foregroundStyle(.secondary)
            Picker("Файл правил", selection: $destination) {
                Text(".gitignore").tag(IgnoreDestination.repository)
                Text("Локальный info/exclude").tag(IgnoreDestination.local)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("ignore.destination")
            HStack {
                TextField("Путь внутри репозитория", text: $relativePath)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("ignore.path")
                    .onSubmit(addTypedPath)
                Button("Добавить путь", action: addTypedPath)
                    .accessibilityIdentifier("ignore.add")
                    .disabled(relativePath.isEmpty || adding)
                Button("Выбрать…") { choosePaths() }.disabled(adding)
            }
            HStack {
                TextField("Произвольное правило", text: $pattern)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("ignore.pattern")
                    .onSubmit(addPattern)
                Button("Добавить правило", action: addPattern)
                    .accessibilityIdentifier("ignore.addPattern")
                    .disabled(pattern.isEmpty)
            }
            List {
                ForEach(rules, id: \.self) { rule in
                    HStack {
                        Text(rule).monospaced().textSelection(.enabled)
                        Spacer()
                        Button { rules.removeAll { $0 == rule } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Убрать правило")
                    }
                }
            }
            .frame(minHeight: 125)
            .accessibilityIdentifier("ignore.rules")
            if let failure {
                Label(failure, systemImage: "exclamationmark.circle").foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Сохранить правила") {
                    workspace.addIgnoreRules(rules, destination: destination, onSuccess: { dismiss() }, onError: { failure = $0 })
                }
                .accessibilityIdentifier("ignore.save")
                .buttonStyle(.borderedProminent)
                .disabled(rules.isEmpty || adding || workspace.busy != nil)
            }
        }
        .padding(20)
        .frame(width: 635)
        .task {
            if let path = request.path { add([root.appending(path: path)]) }
        }
    }

    private func addPattern() {
        do {
            _ = try IgnoreRules.appending([pattern], to: Data())
            if !rules.contains(pattern) { rules.append(pattern) }
            pattern = ""
            failure = nil
        } catch { failure = language.message(error) }
    }

    private func addTypedPath() {
        guard !adding else { return }
        let path = relativePath.hasSuffix("/") ? String(relativePath.dropLast()) : relativePath
        guard !path.isEmpty else { return }
        do {
            _ = try IgnoreEntry(path: path, isDirectory: false).pattern()
            add([root.appending(path: path)])
        } catch { failure = language.message(error) }
    }

    private func choosePaths() {
        let urls = workspace.dependencies.desktop.open(language.text("Файлы и папки для .gitignore"), language.text("Добавить"), root, true, true, true)
        add(urls)
    }

    private func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        adding = true
        Task {
            defer { adding = false }
            do {
                let entries = try await workspace.dependencies.ignoreEntries(urls, root)
                for pattern in try entries.map({ try $0.pattern() }) where !rules.contains(pattern) { rules.append(pattern) }
                relativePath = ""
                failure = nil
            } catch { failure = language.message(error) }
        }
    }
}

#if DEBUG
#Preview {
    IgnoreEditor(workspace: PreviewFixtures.workspace(), root: PreviewFixtures.repository.root, request: IgnoreRequest(path: nil))
}
#endif
