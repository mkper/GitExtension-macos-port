import Foundation

public struct Commit: Identifiable, Hashable, Sendable {
    public let id: String
    public let parents: [String]
    public let author: String
    public let email: String
    public let date: Date
    public let subject: String
    public let decorations: [String]
    public var shortID: String { String(id.prefix(8)) }
}
