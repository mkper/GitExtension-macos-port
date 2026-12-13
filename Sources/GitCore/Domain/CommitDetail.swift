import Foundation

public struct CommitDetail: Sendable {
    public let message: String
    public let files: [ChangedFile]
}
