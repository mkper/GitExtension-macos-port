import GitCore
import SwiftUI

struct BranchBatchView: View {
    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    let batch: BranchBatch
    @State private var selected: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(LocalizedStringKey(batch.title)).font(.title2.bold())
            if batch.entries.isEmpty {
                ContentUnavailableView("Нет подходящих веток", systemImage: "arrow.triangle.branch")
                    .frame(height: 140)
            } else {
                List(batch.entries) { branch in
                    Toggle(isOn: .init(get: { selected.contains(branch.id) }, set: { enabled in
                        if enabled { selected.insert(branch.id) }
                        else { selected.remove(branch.id) }
                    })) {
                        Text(branch.id).font(.callout.monospaced())
                    }
                }
                .frame(height: 240)
                HStack {
                    Button("Выбрать всё") { selected = Set(batch.entries.map(\.id)) }
                    Button("Снять выбор") { selected.removeAll() }
                }
            }
            HStack {
                Spacer()
                Button("Закрыть") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(LocalizedStringKey(batch.kind == .create ? "Создать" : "Удалить"), role: batch.kind == .delete ? .destructive : nil) {
                    let entries = batch.entries.filter { selected.contains($0.id) }
                    dismiss()
                    workspace.execute(entries, kind: batch.kind)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selected.isEmpty)
            }
        }
        .padding(22).frame(width: 505)
    }
}

#if DEBUG
#Preview {
    BranchBatchView(workspace: PreviewFixtures.workspace(), batch: BranchBatch(kind: .create, entries: [.init(id: "topic", source: "origin/topic")]))
}
#endif
