import Foundation

extension DiffPatch {
    public struct Hunk: Identifiable, Sendable {
        public let id: Int
        public let header: String
        public let lines: [String]
    }
}
