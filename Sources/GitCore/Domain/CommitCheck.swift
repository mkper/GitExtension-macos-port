import Foundation

public struct CommitCheck: Sendable {
    public let name: String
    public let state: String
    public let url: URL?

    public var symbol: String {
        switch state {
        case "success", "succeeded": "checkmark.circle.fill"
        case "failure", "failed", "error", "timed_out": "xmark.circle.fill"
        default: "circle.dotted"
        }
    }
}
