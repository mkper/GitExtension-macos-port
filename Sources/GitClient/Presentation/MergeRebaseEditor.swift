import GitCore
import SwiftUI

struct MergeRebaseEditor: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Binding var lines: [String]
    @State private var selection: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            List(selection: $selection) {
                ForEach(lines.indices, id: \.self) { index in
                    HStack {
                        Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                        TextField("Команда Git", text: $lines[index]).font(.body.monospaced())
                    }
                    .tag(index)
                }
            }
            .frame(height: 265)
            HStack {
                Menu("Добавить") {
                    Button("label") { insert("label ") }
                    Button("reset") { insert("reset ") }
                    Button("merge") { insert("merge ") }
                }
                Button { move(by: -1) } label: { Image(systemName: "arrow.up") }
                    .accessibilityLabel("Выше").disabled(!canMove(by: -1))
                Button { move(by: 1) } label: { Image(systemName: "arrow.down") }
                    .accessibilityLabel("Ниже").disabled(!canMove(by: 1))
                Button {
                    guard let selection, lines.indices.contains(selection) else { return }
                    lines.remove(at: selection)
                    self.selection = nil
                } label: { Image(systemName: "minus") }
                .accessibilityLabel("Удалить строку").disabled(selection == nil)
            }
            if let validationError {
                Label(validationError, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private var validationError: String? {
        do {
            try RebaseTodo.validate(lines)
            return nil
        } catch {
            return language.message(error)
        }
    }

    private func insert(_ instruction: String) {
        let index = selection.map { min($0 + 1, lines.count) } ?? lines.count
        lines.insert(instruction, at: index)
        selection = index
    }

    private func canMove(by offset: Int) -> Bool {
        guard let selection else { return false }
        return lines.indices.contains(selection) && lines.indices.contains(selection + offset)
    }

    private func move(by offset: Int) {
        guard let selection, canMove(by: offset) else { return }
        lines.swapAt(selection, selection + offset)
        self.selection = selection + offset
    }
}

#if DEBUG
#Preview {
    MergeRebaseEditor(lines: .constant(PreviewFixtures.mergeTodo)).padding().frame(width: 650)
}
#endif
