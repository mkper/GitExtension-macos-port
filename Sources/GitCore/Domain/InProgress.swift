import Foundation

public enum InProgress: String, Sendable {
    case merge, rebase, cherryPick = "cherry-pick", revert, apply = "am", bisect
}
