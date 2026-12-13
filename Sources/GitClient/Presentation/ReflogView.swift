import GitCore
import SwiftUI

struct ReflogView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let workspace: Workspace
    @State private var events: [Event] = []
    @State private var filter = ""
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Фильтр по ссылке, хешу или операции", text: $filter)
                    .accessibilityIdentifier("reflog.filter")
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 380)
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Text(events.count, format: .number).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(12)
            Divider()
            if events.isEmpty {
                ContentUnavailableView(error == nil ? "Журнал ссылок пуст" : "Журнал недоступен", systemImage: "clock.arrow.circlepath",
                                       description: error.map { Text($0) })
            } else {
                List(events.filter { event in
                    filter.isEmpty || [event.ref, event.hash, event.message].contains { $0.localizedStandardContains(filter) }
                }) { event in
                    HStack(spacing: 12) {
                        Text(event.hash.prefix(8)).font(.caption.monospaced()).foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(event.message).lineLimit(1)
                            Text(event.ref).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(event.date, format: .dateTime).font(.caption).foregroundStyle(.secondary)
                        Button("Коммит") { workspace.navigateTo(event.hash) }
                    }
                    .contextMenu {
                        Button("Копировать хеш") { workspace.copy(event.hash) }
                        Button("Восстановить в новую ветку…") { workspace.newBranch(from: event.hash) }
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.plain)
            }
        }
        .task(id: [workspace.repository?.root.path ?? "", String(workspace.statusRevision)]) {
            guard let repository = workspace.repository else { return }
            loading = true
            defer { loading = false }
            do {
                let output = try await repository.commands.text(["reflog", "show", "--all", "-n", "1500",
                                                            "--date=unix", "--format=%H%x00%gD%x00%gs"])
                guard !Task.isCancelled else { return }
                events = output.split(separator: "\n").enumerated().compactMap { position, row in
                    let fields = row.components(separatedBy: "\0")
                    guard fields.count == 3, let range = fields[1].range(of: "@{", options: .backwards),
                          let seconds = Double(fields[1][range.upperBound...].dropLast()) else { return nil }
                    return Event(id: position, hash: fields[0], ref: String(fields[1][..<range.lowerBound]),
                                 message: fields[2], date: Date(timeIntervalSince1970: seconds))
                }
                error = nil
            } catch {
                if !Task.isCancelled { self.error = language.message(error) }
            }
        }
    }
}

#if DEBUG
#Preview {
    ReflogView(workspace: PreviewFixtures.workspace(page: .reflog)).frame(width: 720, height: 470)
}
#endif
