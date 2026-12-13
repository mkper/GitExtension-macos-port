import GitCore
import SwiftUI

struct ChangeMark: View {
    let status: String
    private var letter: String { String(status.prefix(1)) }
    private var color: Color {
        switch letter {
        case "A", "?": .green
        case "D": .red
        case "R", "C": .purple
        case "U", "!": .orange
        default: .blue
        }
    }
    var body: some View {
        Text(letter)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .frame(width: 19, height: 17)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
            .accessibilityLabel("Статус Git: \(status)")
    }
}

#if DEBUG
#Preview {
    HStack { ChangeMark(status: "M"); ChangeMark(status: "A"); ChangeMark(status: "D"); ChangeMark(status: "U") }.padding()
}
#endif
