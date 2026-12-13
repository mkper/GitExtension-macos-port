import Foundation

extension GitHubPullRequest {
    public struct User: Decodable, Hashable, Sendable { public let login: String }
}
