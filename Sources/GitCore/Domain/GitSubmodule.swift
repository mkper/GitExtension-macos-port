import Foundation

public struct GitSubmodule: Identifiable, Hashable, Sendable {
    public let path: String
    public let revision: String
    public let status: Character
    public var id: String { path }
}
