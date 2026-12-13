import AppKit
import Observation

@MainActor
@Observable
final class FinderRequests {
    static let shared = FinderRequests()
    var directory: URL?
}
