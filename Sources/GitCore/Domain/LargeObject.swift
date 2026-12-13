import Foundation

public struct LargeObject: Identifiable, Sendable {
    public let id: String
    public let size: Int
    public let path: String?
}
