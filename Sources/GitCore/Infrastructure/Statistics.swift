import Foundation

extension Repository {
    public func impact() async throws -> [AuthorImpact] {
        let raw = try await git.text(["log", "--all", "--no-merges", "--no-renames", "--no-show-signature",
                                      "--format=%x00%H%x00%aN%x00%aE", "--numstat", "-z"])
        let chunks = raw.split(separator: "\0")
        var data: [String: (name: String, commits: Int, additions: Int, deletions: Int)] = [:]
        var current: String?
        var index = 0
        while index < chunks.count {
            let chunk = chunks[index].drop { $0 == "\n" }
            if !chunk.contains("\t"), [40, 64].contains(chunk.count), index + 2 < chunks.count {
                let name = String(chunks[index + 1])
                let email = String(chunks[index + 2])
                let key = email.isEmpty ? name : email
                data[key, default: (name, 0, 0, 0)].commits += 1
                current = key
                index += 3
            } else {
                if let current {
                    let stat = chunk.split(separator: "\t", maxSplits: 2)
                    if stat.count == 3, let additions = Int(stat[0]), let deletions = Int(stat[1]) {
                        data[current]?.additions += additions
                        data[current]?.deletions += deletions
                    }
                }
                index += 1
            }
        }
        return data.map {
            AuthorImpact(id: $0.key, name: $0.value.name, commits: $0.value.commits,
                         additions: $0.value.additions, deletions: $0.value.deletions)
        }
        .sorted { $0.additions + $0.deletions > $1.additions + $1.deletions }
    }

    public func largestBlobs(limit: Int) async throws -> [LargeObject] {
        async let info = git.text(["cat-file", "--batch-all-objects", "--unordered",
                                   "--batch-check=%(objectname) %(objecttype) %(objectsize)"])
        async let reachable = git.text(["rev-list", "--objects", "--all"])
        let objects = try await info
        let history = try await reachable
        let blobs = objects.split(separator: "\n").compactMap { row -> (String, Int)? in
            let parts = row.split(separator: " ")
            guard parts.count == 3, parts[1] == "blob", let size = Int(parts[2]) else { return nil }
            return (String(parts[0]), size)
        }.sorted { $0.1 > $1.1 }.prefix(max(0, limit))
        let identities = Set(blobs.map(\.0))
        var paths: [String: String] = [:]
        for row in history.split(separator: "\n") {
            let parts = row.split(separator: " ", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = String(parts[0])
            if identities.contains(key), paths[key] == nil { paths[key] = String(parts[1]) }
        }
        return blobs.map { LargeObject(id: $0.0, size: $0.1, path: paths[$0.0]) }
    }
}
