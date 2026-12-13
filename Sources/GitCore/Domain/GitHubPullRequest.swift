import Foundation

public struct GitHubPullRequest: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let number: Int
    public let title: String
    public let body: String?
    public let state: String
    public let draft: Bool?
    public let user: User?
    public let head: Ref
    public let base: Ref
    public let htmlUrl: URL
}
