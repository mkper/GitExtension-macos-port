import Foundation

public struct GitRef: Identifiable, Hashable, Sendable {
    public let id: String
    public let object: String
    public let upstream: String
    public let tracking: String
    public let isCurrent: Bool

    public var name: String {
        for prefix in ["refs/heads/", "refs/remotes/", "refs/tags/"] where id.hasPrefix(prefix) {
            return String(id.dropFirst(prefix.count))
        }
        return id
    }
    public var isLocal: Bool { id.hasPrefix("refs/heads/") }
    public var isRemote: Bool { id.hasPrefix("refs/remotes/") }
    public var isTag: Bool { id.hasPrefix("refs/tags/") }
}
