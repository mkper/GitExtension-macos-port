import Foundation

public protocol RepositoryWatching: Sendable {
    func changes(at location: RepositoryWatchLocation) -> AsyncStream<Void>
}
