import CoreServices
import Foundation

final class FileEventStream: @unchecked Sendable {
    private let queue = DispatchQueue(label: "GitClient.FSEvents")
    private let metadataRoots: [String]
    private let continuation: AsyncStream<Void>.Continuation
    // Both creation and disposal run on the same serial queue.
    private var stream: FSEventStreamRef?
    private var pending: DispatchWorkItem?

    init(metadataRoots: [String], continuation: AsyncStream<Void>.Continuation) {
        self.metadataRoots = metadataRoots
        self.continuation = continuation
    }

    func start(_ paths: [String]) -> Bool {
        queue.sync {
            var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                               retain: nil, release: nil, copyDescription: nil)
            let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
            guard let stream = FSEventStreamCreate(nil, { _, context, count, paths, flags, _ in
                guard let context else { return }
                let owner = Unmanaged<FileEventStream>.fromOpaque(context).takeUnretainedValue()
                let objects = unsafeBitCast(paths, to: CFArray.self) as NSArray
                let names = objects as? [String] ?? []
                let rescanFlags = UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
                if (0..<count).contains(where: { flags[$0] & rescanFlags != 0 }) ||
                    names.contains(where: owner.isRelevant) {
                    owner.schedule()
                }
            }, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.12, flags) else {
                return false
            }
            FSEventStreamSetDispatchQueue(stream, queue)
            guard FSEventStreamStart(stream) else {
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
                return false
            }
            self.stream = stream
            return true
        }
    }

    private func isRelevant(_ path: String) -> Bool {
        for root in metadataRoots {
            if path == root { return true }
            if path.hasPrefix(root + "/") {
                let relative = path.dropFirst(root.count + 1)
                return relative != "objects" && !relative.hasPrefix("objects/") && !relative.hasSuffix(".lock")
            }
        }
        return true
    }

    private func schedule() {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.continuation.yield(()) }
        pending = item
        queue.asyncAfter(deadline: .now() + .milliseconds(320), execute: item)
    }

    func stop() {
        queue.async { [self] in
            pending?.cancel()
            pending = nil
            guard let stream else { return }
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }
}
