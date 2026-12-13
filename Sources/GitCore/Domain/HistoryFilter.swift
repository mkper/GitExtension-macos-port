import Foundation

public struct HistoryFilter: Codable, Equatable, Sendable {
    public var ref: String?
    public var path = ""
    public var author = ""
    public var message = ""
    public var contents = ""
    public var includeReflog = false
    public var firstParent = false
    public init() {}
}
