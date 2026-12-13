import Foundation

public struct GitHubProject: Decodable, Sendable {
    public let fullName: String
    public let defaultBranch: String?
    public let htmlUrl: URL
    public let cloneUrl: URL
    public let parent: Parent?
}
