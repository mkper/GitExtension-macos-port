import CoreServices
import Foundation

public struct FileSystemWatcher: RepositoryWatching {
    public init() {}
    public func changes(at location: RepositoryWatchLocation) -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let roots = Array(Set([location.root, location.gitDir, location.commonGitDir].map {
                $0.resolvingSymlinksInPath().path
            }))
            let metadataRoots = [location.gitDir, location.commonGitDir].map { $0.resolvingSymlinksInPath().path }
            let lease = FileEventStream(metadataRoots: metadataRoots, continuation: continuation)
            continuation.onTermination = { [lease] _ in lease.stop() }
            if !lease.start(roots) { continuation.finish() }
        }
    }
}
