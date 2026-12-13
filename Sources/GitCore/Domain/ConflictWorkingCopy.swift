import Foundation

enum ConflictWorkingCopy: Equatable, Sendable {
    case text(Data)
    case other(Data)
    case missing
    case symlink(String)
    case submodule
    case large(size: UInt64, modification: Date, inode: UInt64)

    static let sizeLimit = 5_000_000
}
