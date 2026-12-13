import Foundation

public struct GraphRow: Equatable, Sendable {
    public let column: Int
    public let color: Int
    public let before: [Edge]
    public let after: [Edge]
    public let width: Int
}
