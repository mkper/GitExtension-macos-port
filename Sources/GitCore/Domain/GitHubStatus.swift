import Foundation

public struct GitHubStatus: Decodable, Identifiable, Sendable {
    public let id: Int
    public let context: String
    public let state: String
    public let description: String?
    public let targetUrl: URL?
}
