import Foundation

extension GitHubProject {
    public struct Parent: Decodable, Sendable {
        public let fullName: String
        public let cloneUrl: URL
        public let sshUrl: String
    }
}
