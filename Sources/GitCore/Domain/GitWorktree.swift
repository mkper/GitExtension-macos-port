import Foundation

public struct GitWorktree: Identifiable, Hashable, Sendable {
    public let path: String
    public let revision: String
    public let branch: String
    public let isBare: Bool
    public let locked: Bool
    public var id: String { path }
}
