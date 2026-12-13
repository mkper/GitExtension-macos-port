import Foundation

public struct IgnoreEntry: Hashable, Sendable {
    public let path: String
    public let isDirectory: Bool

    public init(path: String, isDirectory: Bool) {
        self.path = path
        self.isDirectory = isDirectory
    }

    public func pattern() throws -> String {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, !path.utf8.contains(where: { [0, 10, 13].contains($0) }),
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.lowercased() != ".git" }) else {
            throw GitError(localized: "Для этого пути нельзя создать правило .gitignore.")
        }
        let literal = path.reduce(into: "") { result, character in
            if "\\*?[] ".contains(character) { result.append("\\") }
            result.append(character)
        }
        return "/" + literal + (isDirectory ? "/" : "")
    }
}
