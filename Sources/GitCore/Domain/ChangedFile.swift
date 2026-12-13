import Foundation

public struct ChangedFile: Identifiable, Hashable, Sendable {
    public let status: String
    public let path: String
    public let originalPath: String?
    public var id: String { path }
    public var paths: [String] { [path] + (originalPath.map { [$0] } ?? []) }
}
