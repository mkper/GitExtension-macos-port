import GitCore
import SwiftUI

struct PromptView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Environment(\.dismiss) private var dismiss
    @State var prompt: Prompt
    @FocusState private var focus: String?

    private var canSubmit: Bool {
        prompt.fields.allSatisfy { !$0.required || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(language.text(prompt.title)).font(.title2.bold())
                .accessibilityIdentifier("prompt.title")
            Text(language.text(prompt.detail)).foregroundStyle(.secondary).textSelection(.enabled)
            if !prompt.fields.isEmpty {
                ForEach($prompt.fields) { $field in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(language.text(field.label)).font(.callout.weight(.medium))
                            .accessibilityIdentifier("prompt.field." + field.id)
                        if field.multiline {
                            TextEditor(text: $field.value)
                                .padding(4).frame(height: 90)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                                .accessibilityLabel(language.text(field.label))
                                .focused($focus, equals: field.id)
                        } else {
                            TextField(language.text(field.label), text: $field.value, prompt: Text(language.text(field.placeholder)))
                                .labelsHidden().textFieldStyle(.roundedBorder)
                                .focused($focus, equals: field.id)
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(language.text(prompt.label), role: prompt.destructive ? .destructive : nil) {
                    let values = Dictionary(uniqueKeysWithValues: prompt.fields.map {
                        ($0.id, $0.multiline ? $0.value : $0.value.trimmingCharacters(in: .whitespacesAndNewlines))
                    })
                    dismiss()
                    Task { @MainActor in
                        // Let SwiftUI finish removing the sheet before a follow-up file panel.
                        await Task.yield()
                        prompt.submit(values)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)
            }
        }
        .padding(22)
        .frame(width: 480)
        .onAppear { focus = prompt.fields.first?.id }
    }
}

#if DEBUG
#Preview {
    PromptView(prompt: Prompt("Создать ветку", "Укажите имя будущей ветки", fields: [.init("name", "Имя", value: "topic")]) { _ in })
}
#endif
