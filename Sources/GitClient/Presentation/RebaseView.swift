import GitCore
import SwiftUI

struct RebaseView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    enum RebaseAction: String, CaseIterable {
        case pick, reword, edit, squash, fixup, drop
    }

    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    @State var plan: RebasePlan
    @State private var selection: String?

    private var pendingMessages: Bool {
        plan.rows.contains { $0.action == "reword" && $0.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Интерактивный rebase").font(.title2.bold())
            Text(plan.base.map { language.format("База %@", String($0.prefix(12))) } ?? language.text("Вся история текущей ветки"))
                .font(.callout.monospaced()).foregroundStyle(.secondary)
            if plan.mergeTodo != nil {
                MergeRebaseEditor(lines: Binding(get: { plan.mergeTodo ?? [] }, set: { plan.mergeTodo = $0 }))
            } else {
                linearEditor
            }
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Начать rebase") {
                    dismiss()
                    workspace.startRebase(plan)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canStart)
            }
        }
        .padding(22)
        .frame(width: 650)
    }

    private var canStart: Bool {
        if let lines = plan.mergeTodo { return (try? RebaseTodo.validate(lines)) != nil }
        return !pendingMessages &&
            !["fixup", "squash"].contains(plan.rows.first(where: { $0.action != "drop" })?.action ?? "")
    }

    private var linearEditor: some View {
        VStack {
            List(selection: $selection) {
                ForEach($plan.rows) { $row in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 12) {
                            Text(row.id.prefix(8)).monospaced().foregroundStyle(.secondary)
                            Text(row.subject).lineLimit(1)
                            Spacer()
                            Picker("Действие", selection: $row.action) {
                                ForEach(RebaseAction.allCases, id: \.rawValue) { action in
                                    Text(action.rawValue).tag(action.rawValue)
                                }
                            }
                            .labelsHidden().frame(width: 112)
                        }
                        if row.action == "reword" {
                            TextField("Новое сообщение", text: $row.message, axis: .vertical)
                                .textFieldStyle(.roundedBorder).lineLimit(1...4)
                        }
                    }
                    .tag(row.id)
                }
            }
            .frame(height: 220)
            HStack {
                Button { move(-1) } label: { Label("Выше", systemImage: "arrow.up") }.disabled(!canMove(-1))
                Button { move(1) } label: { Label("Ниже", systemImage: "arrow.down") }.disabled(!canMove(1))
                Spacer()

            }
        }
    }

    private func canMove(_ offset: Int) -> Bool {
        guard let index = plan.rows.firstIndex(where: { $0.id == selection }) else { return false }
        return plan.rows.indices.contains(index + offset)
    }

    private func move(_ offset: Int) {
        guard let index = plan.rows.firstIndex(where: { $0.id == selection }), canMove(offset) else { return }
        plan.rows.swapAt(index, index + offset)
    }
}

#if DEBUG
#Preview("Линейный план") {
    RebaseView(workspace: PreviewFixtures.workspace(), plan: RebasePlan(base: nil, head: PreviewRepository.commit.id, rows: [.init(id: PreviewRepository.commit.id, subject: PreviewRepository.commit.subject)]))
}
#Preview("План со слияниями") {
    RebaseView(workspace: PreviewFixtures.workspace(), plan: RebasePlan(base: nil, head: PreviewRepository.commit.id, rows: [], mergeTodo: PreviewFixtures.mergeTodo))
}
#endif
