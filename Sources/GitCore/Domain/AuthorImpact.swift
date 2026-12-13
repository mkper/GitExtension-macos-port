import Foundation

public struct AuthorImpact: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let commits: Int
    public let additions: Int
    public let deletions: Int
}
