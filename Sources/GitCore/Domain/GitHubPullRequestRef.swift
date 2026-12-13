import Foundation

extension GitHubPullRequest {
    public struct Ref: Decodable, Hashable, Sendable { public let label: String }
}
