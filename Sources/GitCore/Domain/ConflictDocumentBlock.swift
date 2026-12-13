import Foundation

extension ConflictDocument {
    public struct Block: Identifiable, Sendable {
        public let id: Int
        public let line: Int
        public let current: String
        public let ancestor: String?
        public let incoming: String
        let original: String

        public func text(for resolution: Resolution) -> String? {
            switch resolution {
            case .current: current
            case .ancestor: ancestor
            case .incoming: incoming
            case .currentThenIncoming: current + incoming
            case .incomingThenCurrent: incoming + current
            case .custom(let value): ConflictDocument.separateFollowingLines(value, using: original)
            }
        }
    }
}
