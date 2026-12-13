import Foundation

public struct Change: Identifiable, Hashable, Sendable {
    public let path: String
    public let originalPath: String?
    public let index: Character
    public let working: Character
    public var id: String { path }
    public var isConflict: Bool { ["DD", "AU", "UD", "UA", "DU", "AA", "UU"].contains(String([index, working])) }
    public var isUntracked: Bool { index == "?" }
    public var isStaged: Bool { index != " " && !isUntracked && !isConflict }
    public var isUnstaged: Bool { working != " " || isConflict }
    public var paths: [String] { [path] + (originalPath.map { [$0] } ?? []) }
}
