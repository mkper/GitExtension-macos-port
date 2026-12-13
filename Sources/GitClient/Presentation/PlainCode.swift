import GitCore
import SwiftUI

struct PlainCode: View {
    let text: String
    @AppStorage("diffFontSize") private var fontSize = 12.0

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            Text(text)
                .font(.system(size: fontSize, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if DEBUG
#Preview {
    PlainCode(text: "# Example\nNew description\n").frame(width: 500, height: 250)
}
#endif
