import Foundation

public struct DiffPatch: Sendable {
    public let header: [String]
    public let hunks: [Hunk]
    public let canSelectLines: Bool

    public init(_ raw: String) {
        var lines = raw.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        let start = lines.firstIndex { $0.hasPrefix("@@ ") } ?? lines.endIndex
        header = Array(lines[..<start])
        var result: [Hunk] = []
        var current = start
        while current < lines.count {
            let next = lines[(current + 1)...].firstIndex { $0.hasPrefix("@@ ") } ?? lines.endIndex
            result.append(Hunk(id: result.count, header: lines[current], lines: Array(lines[(current + 1)..<next])))
            current = next
        }
        hunks = result
        canSelectLines = header.filter { $0.hasPrefix("diff --git ") }.count == 1 &&
            !lines.dropFirst().contains { $0.hasPrefix("diff --git ") } &&
            !header.contains { line in
                ["new file mode", "deleted file mode", "rename ", "copy ", "old mode", "new mode"].contains { line.hasPrefix($0) }
            } && !hunks.isEmpty
    }

    public func selection(hunk index: Int, lines selected: Set<Int>?, reverse: Bool) -> String? {
        guard canSelectLines, hunks.indices.contains(index) else { return nil }
        let hunk = hunks[index]
        let ranges = hunk.header.split(separator: " ", maxSplits: 4)
        guard ranges.count >= 4 else { return nil }
        let source = reverse ? ranges[2] : ranges[1]
        let sourceParts = source.dropFirst().split(separator: ",")
        guard let first = sourceParts.first, let start = Int(first) else { return nil }
        let originalCount = sourceParts.count == 2 ? Int(sourceParts[1]) : 1

        var result: [String] = []
        var oldCount = 0
        var newCount = 0
        var changed = false
        var includeMarker = false
        for (lineIndex, line) in hunk.lines.enumerated() {
            guard let marker = line.first else { continue }
            if marker == "\\" {
                if includeMarker { result.append(line) }
                continue
            }
            let sign: Character = reverse && marker == "+" ? "-" : reverse && marker == "-" ? "+" : marker
            let include = selected?.contains(lineIndex) ?? true
            switch (sign, include) {
            case ("+", true):
                result.append("+" + line.dropFirst())
                newCount += 1
                changed = true
                includeMarker = true
            case ("-", true):
                result.append("-" + line.dropFirst())
                oldCount += 1
                changed = true
                includeMarker = true
            case ("-", false), (" ", _):
                result.append(" " + line.dropFirst())
                oldCount += 1
                newCount += 1
                includeMarker = true
            default:
                includeMarker = false
            }
        }
        guard changed else { return nil }
        let newStart = newCount == 0 ? max(0, start - 1) : originalCount == 0 ? start + 1 : start
        let headers = header.filter {
            $0.hasPrefix("diff --git ") || $0.hasPrefix("--- ") || $0.hasPrefix("+++ ")
        }
        return (headers + ["@@ -\(start),\(oldCount) +\(newStart),\(newCount) @@"] + result)
            .joined(separator: "\n") + "\n"
    }
}
