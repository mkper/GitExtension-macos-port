import Foundation

public struct GitHubCheck: Decodable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let status: String
    public let conclusion: String?
    public let detailsUrl: URL?
}
