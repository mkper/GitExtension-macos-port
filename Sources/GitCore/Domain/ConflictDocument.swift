import Foundation

public struct ConflictDocument: Sendable {
    public enum Resolution: Equatable, Sendable {
        case current, ancestor, incoming, currentThenIncoming, incomingThenCurrent, custom(String)
    }

    private enum Marker: UInt8 {
        case start = 60, ancestor = 124, separator = 61, end = 62
    }

    private enum Segment: Sendable {
        case unchanged(String)
        case conflict(Block)
    }

    public let blocks: [Block]
    public let hasMalformedMarkers: Bool
    private let segments: [Segment]

    public init(text: String, markerSize: Int = 7) {
        let lines = Self.lines(of: text)
        var segments: [Segment] = []
        var blocks: [Block] = []
        var plainStart = 0
        var start: Int?
        var width: Int?
        var ancestor: Int?
        var separator: Int?
        var malformed = false

        for (index, line) in lines.enumerated() {
            guard let (marker, count) = Self.marker(of: line, size: markerSize) else { continue }
            switch marker {
            case .start:
                if start != nil { malformed = true }
                start = index
                width = count
                ancestor = nil
                separator = nil
            case .ancestor:
                if start != nil, width == count, ancestor == nil, separator == nil {
                    ancestor = index
                } else {
                    malformed = true
                }
            case .separator:
                if start != nil, width == count {
                    if separator == nil { separator = index }
                    else { malformed = true }
                }
            case .end:
                guard let first = start, let split = separator, width == count else {
                    malformed = true
                    continue
                }
                if plainStart < first { segments.append(.unchanged(lines[plainStart..<first].joined())) }
                let block = Block(
                    id: blocks.count,
                    line: first + 1,
                    current: lines[(first + 1)..<(ancestor ?? split)].joined(),
                    ancestor: ancestor.map { lines[($0 + 1)..<split].joined() },
                    incoming: lines[(split + 1)..<index].joined(),
                    original: lines[first...index].joined()
                )
                segments.append(.conflict(block))
                blocks.append(block)
                plainStart = index + 1
                start = nil
                width = nil
                ancestor = nil
                separator = nil
            }
        }

        hasMalformedMarkers = malformed || start != nil
        if hasMalformedMarkers {
            self.blocks = []
            self.segments = [.unchanged(text)]
        } else {
            if plainStart < lines.count { segments.append(.unchanged(lines[plainStart...].joined())) }
            self.blocks = blocks
            self.segments = segments
        }
    }

    public func render(_ resolutions: [Int: Resolution]) -> String {
        var text = ""
        for segment in segments {
            switch segment {
            case .unchanged(let value):
                text += value
            case .conflict(let block):
                text += resolutions[block.id].flatMap { block.text(for: $0) } ?? block.original
            }
        }
        return text
    }

    public static func containsMarkers(in text: String, markerSize: Int) -> Bool {
        lines(of: text).contains { line in
            switch marker(of: line, size: markerSize)?.kind {
            case .start, .ancestor, .end: true
            case .separator, nil: false
            }
        }
    }

    static func separateFollowingLines(_ text: String, using original: String) -> String {
        guard !text.isEmpty, text.utf8.last != 10, original.utf8.last == 10 else { return text }
        return text + (original.utf8.dropLast().last == 13 ? "\r\n" : "\n")
    }

    private static func lines(of text: String) -> [String] {
        // Splitting bytes keeps CRLF intact and preserves a missing final newline.
        var start = text.utf8.startIndex
        var lines: [String] = []
        for index in text.utf8.indices where text.utf8[index] == 10 {
            let end = text.utf8.index(after: index)
            lines.append(String(decoding: text.utf8[start..<end], as: UTF8.self))
            start = end
        }
        if start != text.utf8.endIndex {
            lines.append(String(decoding: text.utf8[start...], as: UTF8.self))
        }
        return lines
    }

    private static func marker(of line: String, size: Int) -> (kind: Marker, count: Int)? {
        let bytes = line.utf8
        guard size > 0, let first = bytes.first, let marker = Marker(rawValue: first) else { return nil }
        let count = bytes.prefix(while: { $0 == first }).count
        // Merge drivers can widen markers, and attributes can change while resolving a conflict.
        guard count == size || count >= 7 else { return nil }
        let suffix = bytes.dropFirst(count)
        switch suffix.first {
        case nil, 10, 13: return (marker, count)
        case 32 where marker != .separator: return (marker, count)
        default: return nil
        }
    }
}
