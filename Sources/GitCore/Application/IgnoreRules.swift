import Foundation

public enum IgnoreRules {
    public static func appending(_ patterns: [String], to data: Data) throws -> Data {
        var seen = Set<Data>()
        let lines = data.split(separator: 10).map { line in
            Data(line.last == 13 ? line.dropLast() : line)
        }
        // A later negation can override an identical pattern earlier in the file.
        let lastNegation = lines.lastIndex { $0.first == 33 } ?? -1
        let present = Set(lines.dropFirst(lastNegation + 1))
        let newline = data.usesCRLF ? Data([13, 10]) : Data([10])
        var output = data
        for pattern in patterns {
            guard !pattern.isEmpty, !pattern.utf8.contains(where: { [0, 10, 13].contains($0) }) else {
                throw GitError(localized: "Правило .gitignore должно занимать одну строку.")
            }
            let bytes = Data(pattern.utf8)
            guard !present.contains(bytes), seen.insert(bytes).inserted else { continue }
            if !output.isEmpty && output.last != 10 { output += newline }
            output += bytes
            output += newline
        }
        return output
    }
}

private extension Data {
    var usesCRLF: Bool {
        guard let newline = firstIndex(of: 10), newline > startIndex else { return false }
        return self[index(before: newline)] == 13
    }
}
