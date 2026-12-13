import Foundation

public struct ConflictFile: Sendable {
    public let path: String
    public let versions: [ConflictStage: Version]
    public let context: ConflictContext
    public let markerSize: Int
    public let text: String?
    public let document: ConflictDocument?
    public let workingFileIssue: String?
    let workingCopy: ConflictWorkingCopy
}
