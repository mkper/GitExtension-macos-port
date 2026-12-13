import GitCore
import SwiftUI

struct SourcePane<Actions: View>: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let title: String
    let text: String?
    let missing: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(language.text(title)).font(.callout.weight(.semibold)).lineLimit(1)
                Spacer()
                actions()
            }
            .controlSize(.small)
            .padding(.horizontal, 11)
            .frame(height: 39)
            .background(.bar)
            Divider()
            if let text {
                if text.isEmpty {
                    Text("Пусто").font(.callout).foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    PlainCode(text: text)
                }
            } else {
                Text(language.text(missing)).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(13).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

#if DEBUG
#Preview {
    SourcePane(title: "Входящие изменения", text: "# Example\nUpdated documentation", missing: "Нет версии") { Button("Взять") {} }.frame(width: 460, height: 245)
}
#endif
