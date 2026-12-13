import Foundation

extension GraphRow {
    public struct Edge: Equatable, Sendable {
        public let start: Int
        public let end: Int
        public let color: Int
    }
}
