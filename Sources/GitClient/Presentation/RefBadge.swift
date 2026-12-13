import AppKit
import GitCore
import SwiftUI

struct RefBadge: View {
    let label: String

    var body: some View {
        let color: Color = label.hasPrefix("tag: ") ? .purple : label.contains("HEAD") ? .blue : .teal
        Text(label.replacingOccurrences(of: "HEAD -> ", with: "").replacingOccurrences(of: "tag: ", with: ""))
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 4))
    }
}

#if DEBUG
#Preview {
    RefBadge(label: "HEAD → main").padding()
}
#endif
