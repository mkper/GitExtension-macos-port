import Foundation

extension ConflictFile {
    public struct Version: Equatable, Sendable {
        public let object: String
        public let mode: String

        public var isRegularFile: Bool { mode == "100644" || mode == "100755" }
    }
}
