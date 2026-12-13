import AppKit
import GitCore
import SwiftUI

struct GraphCell: View {
    let row: GraphRow
    let spacing: CGFloat
    let isolated: Bool
    private let colors: [Color] = [.blue, .orange, .teal, .purple, .pink, .mint, .indigo, .brown]

    var body: some View {
        Canvas { context, size in
            let mid = size.height / 2
            func lane(_ index: Int) -> CGFloat { 6 + CGFloat(index) * spacing }
            func draw(_ edges: [GraphRow.Edge], from y1: CGFloat, to y2: CGFloat) {
                for edge in edges {
                    var path = Path()
                    let x1 = lane(edge.start)
                    let x2 = lane(edge.end)
                    let center = (y1 + y2) / 2
                    path.move(to: CGPoint(x: x1, y: y1))
                    path.addCurve(to: CGPoint(x: x2, y: y2), control1: CGPoint(x: x1, y: center),
                                  control2: CGPoint(x: x2, y: center))
                    context.stroke(path, with: .color(colors[edge.color % colors.count].opacity(0.77)), lineWidth: 1.6)
                }
            }
            if !isolated {
                draw(row.before, from: 0, to: mid)
                draw(row.after, from: mid, to: size.height)
            }
            let x = isolated ? 6 : lane(row.column)
            let dot = CGRect(x: x - 3.7, y: mid - 3.7, width: 7.4, height: 7.4)
            context.fill(Path(ellipseIn: dot), with: .color(colors[row.color % colors.count]))
        }
    }
}

#if DEBUG
#Preview {
    GraphCell(row: RevisionGraph.rows([PreviewRepository.commit, PreviewRepository.parent])[0], spacing: 14, isolated: false).frame(width: 150, height: 46)
}
#endif
