import Foundation

public enum ConflictContext: Equatable, Sendable {
    case merge, rebase, mergeDuringRebase, other
}
