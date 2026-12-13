import Foundation

public struct GitResult: Sendable {
    public let status: Int32
    public let data: Data
    public let errorData: Data

    public var output: String { String(decoding: data, as: UTF8.self) }
    public var errors: String { String(decoding: errorData, as: UTF8.self) }
}
