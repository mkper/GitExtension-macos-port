import GitCore
import SwiftUI

struct DiffView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let text: String
    var selectionAction: ((Int, Set<Int>?) -> Void)?
    var actionTitle = "В индекс"
    @AppStorage("diffFontSize") private var fontSize = 12.0
    @State private var selection: [Int: Set<Int>] = [:]
    @State private var showHeader = false
    @State private var sideBySide = false

    var body: some View {
        let patch = DiffPatch(text)
        if text.isEmpty {
            ContentUnavailableView("Нет строк для сравнения", systemImage: "text.line.first.and.arrowtriangle.forward")
        } else {
            GeometryReader { geometry in
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if patch.hunks.isEmpty || showHeader {
                            ForEach(Array(patch.header.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 2)
                            }
                        }
                        ForEach(patch.hunks) { hunk in
                            HStack(spacing: 12) {
                                Text(hunk.header)
                                    .foregroundStyle(Color.accentColor)
                                Spacer()
                                if patch.canSelectLines, let selectionAction {
                                    if let selected = selection[hunk.id], !selected.isEmpty {
                                        Button("\(language.text(actionTitle)) · \(selected.count)") { selectionAction(hunk.id, selected) }
                                            .buttonStyle(.borderedProminent)
                                    }
                                    Button("\(language.text(actionTitle)) весь блок") { selectionAction(hunk.id, nil) }
                                        .buttonStyle(.bordered)
                                }
                                if hunk.id == 0, selectionAction == nil {
                                    Button { sideBySide.toggle() } label: { Image(systemName: "rectangle.split.2x1") }
                                        .buttonStyle(.borderless)
                                        .foregroundStyle(sideBySide ? Color.accentColor : Color.secondary)
                                        .help(sideBySide ? "Единый diff" : "Diff в двух колонках")
                                        .accessibilityLabel("Diff в двух колонках")
                                }
                                if hunk.id == 0 {
                                    Button { showHeader.toggle() } label: { Image(systemName: "doc.text") }
                                        .buttonStyle(.borderless)
                                        .help("Показать или скрыть заголовок патча")
                                        .accessibilityLabel("Заголовок патча")
                                }
                            }
                            .controlSize(.small)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 25)
                            .background(Color.accentColor.opacity(0.095))
                            if sideBySide, selectionAction == nil {
                                ForEach(pairedLines(hunk), id: \.id) { row in
                                    HStack(spacing: 0) {
                                        splitLine(row.left, left: true, width: geometry.size.width / 2)
                                        Divider()
                                        splitLine(row.right, left: false, width: geometry.size.width / 2)
                                    }
                                }
                            } else {
                                ForEach(lineNumbers(hunk), id: \.index) { row in
                                    unifiedLine(row, hunk: hunk, patch: patch)
                                }
                            }

                        }
                    }
                    .font(.system(size: fontSize, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(minWidth: geometry.size.width, alignment: .leading)
                    .padding(.bottom, 12)
                }
            }
            .onChange(of: text) { selection.removeAll() }
        }
    }

    private func unifiedLine(_ row: Line, hunk: DiffPatch.Hunk, patch: DiffPatch) -> some View {
        let changed = row.text.hasPrefix("+") || row.text.hasPrefix("-")
        let selected = selection[hunk.id]?.contains(row.index) == true
        let color: Color = row.text.hasPrefix("+") ? .green : row.text.hasPrefix("-") ? .red : .clear
        return HStack(spacing: 8) {
            Text(row.old.map(String.init) ?? "")
                .frame(width: 36, alignment: .trailing)
                .foregroundStyle(.secondary)
            Text(row.new.map(String.init) ?? "")
                .frame(width: 36, alignment: .trailing)
                .foregroundStyle(.secondary)
            if changed, patch.canSelectLines, selectionAction != nil {
                Button {
                    if selected { selection[hunk.id]?.remove(row.index) }
                    else { selection[hunk.id, default: []].insert(row.index) }
                } label: {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(selected ? "Снять выделение строки" : "Выбрать строку")
            }
            Text(row.text.replacingOccurrences(of: "\t", with: "    "))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Color.accentColor.opacity(0.19) : color.opacity(0.10))
    }

    private func splitLine(_ row: Line?, left: Bool, width: CGFloat) -> some View {
        let number = left ? row?.old : row?.new
        let marker = row?.text.first
        let color: Color = marker == "+" ? .green : marker == "-" ? .red : .clear
        return HStack(alignment: .top, spacing: 7) {
            Text(number.map(String.init) ?? "")
                .foregroundStyle(.secondary)
                .frame(width: 35, alignment: .trailing)
            Text(row.map { String($0.text.dropFirst()) }?.replacingOccurrences(of: "\t", with: "    ") ?? "")
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .frame(width: max(0, width - 1), alignment: .leading)
        .background(color.opacity(0.11))
    }

    private func pairedLines(_ hunk: DiffPatch.Hunk) -> [Pair] {
        var rows: [Pair] = []
        var left: [Line] = []
        var right: [Line] = []
        func appendChanges() {
            for index in 0..<max(left.count, right.count) {
                rows.append(Pair(id: rows.count, left: left.indices.contains(index) ? left[index] : nil,
                                 right: right.indices.contains(index) ? right[index] : nil))
            }
            left.removeAll(keepingCapacity: true)
            right.removeAll(keepingCapacity: true)
        }
        for row in lineNumbers(hunk) {
            if row.old != nil && row.new == nil { left.append(row) }
            else if row.old == nil && row.new != nil { right.append(row) }
            else if row.old != nil && row.new != nil {
                appendChanges()
                rows.append(Pair(id: rows.count, left: row, right: row))
            }
        }
        appendChanges()
        return rows
    }

    private func lineNumbers(_ hunk: DiffPatch.Hunk) -> [Line] {
        let ranges = hunk.header.split(separator: " ", maxSplits: 4)
        guard ranges.count >= 4 else {
            return hunk.lines.enumerated().map { Line(index: $0, old: nil, new: nil, text: $1) }
        }
        var old = Int(ranges[1].dropFirst().prefix { $0.isNumber }) ?? 0
        var new = Int(ranges[2].dropFirst().prefix { $0.isNumber }) ?? 0
        return hunk.lines.enumerated().map { index, line in
            switch line.first {
            case "-":
                defer { old += 1 }
                return Line(index: index, old: old, new: nil, text: line)
            case "+":
                defer { new += 1 }
                return Line(index: index, old: nil, new: new, text: line)
            case " ":
                defer { old += 1; new += 1 }
                return Line(index: index, old: old, new: new, text: line)
            default:
                return Line(index: index, old: nil, new: nil, text: line)
            }
        }
    }
}

#if DEBUG
#Preview {
    DiffView(text: PreviewRepository.diff).frame(width: 680, height: 355)
}
#endif
