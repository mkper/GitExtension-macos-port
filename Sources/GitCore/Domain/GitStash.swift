import Foundation

public struct GitStash: Identifiable, Hashable, Sendable {
    public let id: String
    public let object: String
    public let subject: String
}
