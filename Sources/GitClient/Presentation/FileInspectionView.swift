import Charts
import GitCore
import SwiftUI

struct FileInspectionView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    let repository: any RepositoryAccess
    let item: FileInspection
    @State private var mode = "Содержимое"
    @State private var selected: String?
    @State private var revisions: [Revision] = []
    @State private var output = ""
    @State private var historyError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(item.path, systemImage: "doc.text").font(.headline)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                Picker("Представление", selection: $mode) {
                    Text("Содержимое").tag("Содержимое")
                    Text("Diff").tag("Diff")
                    Text("Blame").tag("Blame")
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 238)
                Button("Готово") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            HSplitView {
                if let historyError {
                    Text(historyError).font(.caption).padding(10).frame(width: 244)
                } else {
                    List(revisions, selection: $selected) { revision in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(revision.subject).lineLimit(1)
                            Text("\(revision.id.prefix(8)) · \(revision.author)").font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .tag(revision.id)
                    }
                    .listStyle(.plain)
                    .frame(minWidth: 195, idealWidth: 252)
                }
                if mode == "Diff" { DiffView(text: output) }
                else { PlainCode(text: output) }
            }
        }
        .frame(width: 940, height: 565)
        .task {
            do {
                let snapshot = try await repository.commands.verifyRevision(item.revision)
                let log = try await repository.commands.text(["log", "-300", "--follow", "--no-show-signature", "--format=%H%x00%s%x00%aN", snapshot, "--", item.path])
                guard !Task.isCancelled else { return }
                revisions = log.split(separator: "\n").compactMap { row in
                    let fields = row.components(separatedBy: "\0")
                    guard fields.count == 3 else { return nil }
                    return Revision(id: fields[0], subject: fields[1], author: fields[2])
                }
            } catch { if !Task.isCancelled { historyError = language.message(error) } }
        }
        .task(id: [mode, selected ?? ""]) {
            output = ""
            do {
                let revision = try await repository.commands.verifyRevision(selected ?? item.revision)
                let path = try await historicalPath(at: revision)
                let args: [String]
                switch mode {
                case "Diff":
                    args = ["show", "--format=", "--no-ext-diff", "--no-textconv", "--first-parent",
                            "--diff-merges=first-parent", revision, "--", path]
                case "Blame":
                    args = ["blame", "--date=short", revision, "--", path]
                default:
                    args = ["show", revision + ":" + path]
                }
                let result = try await repository.commands.run(args)
                if !Task.isCancelled {
                    output = result.data.contains(0) ? "Двоичный файл, \(result.data.count) байт." : result.output
                }
            } catch { if !Task.isCancelled { output = language.message(error) } }
        }
    }

    private func historicalPath(at revision: String) async throws -> String {
        guard selected != nil else { return item.path }
        let anchor = try await repository.commands.verifyRevision(item.revision)
        if anchor == revision { return item.path }
        let chain = try await repository.commands.text(["log", "--follow", "-M", "--format=%x00%H", "--name-status", "-z",
                                                   anchor, "--", item.path])
        let fields = chain.split(separator: "\0").map { String($0) }
        var path = item.path
        var index = 0
        while index < fields.count {
            let field = fields[index].trimmingCharacters(in: .newlines)
            if field == revision { return path }
            if field.hasPrefix("R"), Int(field.dropFirst()) != nil, index + 2 < fields.count {
                let old = fields[index + 1]
                let new = fields[index + 2]
                if new == path { path = old }
                index += 3
            } else {
                index += 1
            }
        }
        return item.path
    }
}

#if DEBUG
#Preview {
    FileInspectionView(repository: PreviewFixtures.repository, item: FileInspection(revision: PreviewRepository.commit.id, path: "README.md"))
}
#endif
