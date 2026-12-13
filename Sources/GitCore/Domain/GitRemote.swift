import Foundation

public struct GitRemote: Identifiable, Hashable, Sendable {
    public let name: String
    public let fetchURL: String
    public let pushURL: String
    public var id: String { name }
}
