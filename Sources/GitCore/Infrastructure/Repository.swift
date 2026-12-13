import Foundation

public struct Repository: Sendable {
    public let git: Git
    public let root: URL
    public let gitDir: URL
    public let commonGitDir: URL
    public let isBare: Bool

    public static func open(_ directory: URL, executable: URL) async throws -> Repository {
        let git = Git(directory: directory, executable: executable)
        let bare = try await git.text(["rev-parse", "--is-bare-repository"])
            .trimmingCharacters(in: .newlines) == "true"
        let gitPath = try await git.text(["rev-parse", "--absolute-git-dir"]).removingFinalNewline
        let rootPath = bare ? gitPath : try await git.text(["rev-parse", "--show-toplevel"]).removingFinalNewline
        let sharedPath = try await git.text(["rev-parse", "--path-format=absolute", "--git-common-dir"]).removingFinalNewline
        let root = URL(filePath: rootPath, directoryHint: .isDirectory)
        return Repository(git: Git(directory: root, executable: executable),
                          root: root, gitDir: URL(filePath: gitPath),
                          commonGitDir: URL(filePath: sharedPath), isBare: bare)
    }

    public func status() async throws -> RepositoryStatus {
        async let branchResult = git.text(["symbolic-ref", "--quiet", "--short", "HEAD"], accepting: [0, 1])
        async let headResult = git.run(["rev-parse", "--quiet", "--verify", "HEAD"], accepting: [0, 1])
        async let workingResult = isBare ? "" : git.text(["--no-optional-locks", "status", "--porcelain=v1", "-z", "--untracked-files=all"])
        async let refsResult = git.text(["for-each-ref", "--format=%(refname)%00%(objectname)%00%(upstream:short)%00%(upstream:track)%00%(HEAD)", "refs/heads", "refs/remotes", "refs/tags"])
        async let stashResult = isBare ? "" : git.text(["stash", "list", "--format=%gd%x00%H%x00%gs"])
        async let worktreeResult = git.text(["worktree", "list", "--porcelain", "-z"])
        async let remoteResult = git.text(["remote", "-v"])

        let head = try await headResult
        let branch = try await branchResult.removingFinalNewline
        return try await RepositoryStatus(
            branch: branch.isEmpty ? String(head.output.prefix(8)) : branch,
            hasHead: head.status == 0,
            isBare: isBare,
            changes: Self.parseStatus(workingResult),
            operation: operation(),
            references: Self.parseReferences(refsResult),
            stashes: Self.parseStashes(stashResult),
            worktrees: Self.parseWorktrees(worktreeResult),
            remotes: Self.parseRemotes(remoteResult)
        )
    }

    public func history(_ filter: HistoryFilter, limit: Int) async throws -> [Commit] {
        var args = ["log", "--topo-order", "--max-count=\(limit)", "--no-show-signature",
                    "--decorate=short", "-z",
                    "--format=%H%x00%P%x00%aN%x00%aE%x00%at%x00%s%x00%D"]
        if filter.firstParent { args.append("--first-parent") }
        if filter.includeReflog { args.append("--reflog") }
        if !filter.message.isEmpty { args += ["--fixed-strings", "--regexp-ignore-case", "--grep=\(filter.message)"] }
        if !filter.author.isEmpty { args += ["--fixed-strings", "--regexp-ignore-case", "--author=\(filter.author)"] }
        if !filter.contents.isEmpty { args += ["-S", filter.contents] }
        if let ref = filter.ref {
            args.append(try await git.verifyRevision(ref))
        } else {
            args += ["--all"]
        }
        args.append("--")
        if !filter.path.isEmpty { args.append(filter.path) }
        return try await Self.parseCommits(git.text(args))
    }

    public func detail(_ commit: String, compareWith base: String? = nil) async throws -> CommitDetail {
        let filesArguments: [String]
        if let base {
            filesArguments = ["diff", "--name-status", "-z", "-M", base, commit, "--"]
        } else {
            filesArguments = ["diff-tree", "--no-commit-id", "--root", "--first-parent",
                              "--diff-merges=first-parent", "-r", "--name-status", "-z", "-M", commit, "--"]
        }
        async let files = git.text(filesArguments)
        async let message = git.text(["show", "--no-patch", "--format=%B", "--no-show-signature", commit, "--"])
        return try await CommitDetail(message: message.trimmingCharacters(in: .newlines),
                                      files: Self.parseFiles(files))
    }

    public func commitDiff(_ commit: String, base: String?, file: ChangedFile, ignoreSpace: Bool) async throws -> String {
        let common = ["--no-ext-diff", "--no-textconv", "--no-color", "-M"] + (ignoreSpace ? ["-w"] : [])
        let args = base.map { ["diff"] + common + [$0, commit] }
            ?? (["show", "--format=", "--first-parent", "--diff-merges=first-parent"] + common + [commit])
        return try await git.text(args + ["--"] + file.paths)
    }

    public func workingDiff(_ change: Change, staged: Bool, ignoreSpace: Bool = false) async throws -> String {
        let flags = ["--no-ext-diff", "--no-textconv", "--no-color"] + (ignoreSpace ? ["-w"] : [])
        if change.isUntracked {
            return try await git.text(["diff", "--no-index"] + flags + ["--", "/dev/null", change.path],
                                      accepting: [0, 1])
        }
        let args = ["diff"] + flags + (staged ? ["--cached"] : [])
        return try await git.text(args + ["--"] + change.paths)
    }

    public func changeStage(_ changes: [Change], stage: Bool) async throws {
        let paths = changes.flatMap { stage ? [$0.path] : $0.paths }
        guard !paths.isEmpty else { return }
        if stage {
            _ = try await git.run(["add", "--"] + paths)
        } else if try await git.run(["rev-parse", "--verify", "--quiet", "HEAD"], accepting: [0, 1]).status == 0 {
            _ = try await git.run(["restore", "--staged", "--"] + paths)
        } else {
            _ = try await git.run(["rm", "--cached", "-f", "--"] + paths)
        }
    }

    public func applySelection(_ diff: String, hunk: Int, lines: Set<Int>? = nil, unstage: Bool = false) async throws {
        guard let patch = DiffPatch(diff).selection(hunk: hunk, lines: lines, reverse: unstage) else {
            throw GitError(localized: "Выберите изменённые строки в текстовом diff.")
        }
        _ = try await git.run(["apply", "--cached", "--recount", "--unidiff-zero", "--whitespace=nowarn", "-"],
                              input: Data(patch.utf8))
    }

    public func operation() -> InProgress? {
        let paths: [(String, InProgress)] = [
            ("rebase-apply/applying", .apply), ("rebase-merge", .rebase), ("rebase-apply", .rebase),
            ("MERGE_HEAD", .merge), ("CHERRY_PICK_HEAD", .cherryPick), ("REVERT_HEAD", .revert),
            ("BISECT_START", .bisect)
        ]
        return paths.first { FileManager.default.fileExists(atPath: gitDir.appending(path: $0.0).path) }?.1
    }

    static func parseStatus(_ text: String) -> [Change] {
        let entries = text.split(separator: "\0", omittingEmptySubsequences: true)
        var offset = 0
        var result: [Change] = []
        while offset < entries.count {
            let entry = entries[offset]
            offset += 1
            let flags = Array(entry.prefix(2))
            guard flags.count == 2, entry.count > 3 else { continue }
            var original: String?
            if flags.contains(where: { $0 == "R" || $0 == "C" }), offset < entries.count {
                original = String(entries[offset])
                offset += 1
            }
            result.append(Change(path: String(entry.dropFirst(3)), originalPath: original,
                                 index: flags[0], working: flags[1]))
        }
        return result
    }

    static func parseCommits(_ text: String) -> [Commit] {
        let fields = text.components(separatedBy: "\0")
        return stride(from: 0, to: max(0, fields.count - 6), by: 7).compactMap { index in
            guard !fields[index].isEmpty else { return nil }
            return Commit(id: fields[index], parents: fields[index + 1].split(separator: " ").map(String.init),
                          author: fields[index + 2], email: fields[index + 3],
                          date: Date(timeIntervalSince1970: Double(fields[index + 4]) ?? 0),
                          subject: fields[index + 5],
                          decorations: fields[index + 6].components(separatedBy: ", ").filter { !$0.isEmpty })
        }
    }

    static func parseReferences(_ text: String) -> [GitRef] {
        text.split(separator: "\n").compactMap { row in
            let fields = row.components(separatedBy: "\0")
            guard fields.count == 5, !fields[0].hasSuffix("/HEAD") || !fields[0].hasPrefix("refs/remotes/") else { return nil }
            return GitRef(id: fields[0], object: fields[1], upstream: fields[2], tracking: fields[3], isCurrent: fields[4] == "*")
        }
    }

    static func parseStashes(_ text: String) -> [GitStash] {
        text.split(separator: "\n").compactMap { row in
            let fields = row.components(separatedBy: "\0")
            guard fields.count == 3 else { return nil }
            return GitStash(id: fields[0], object: fields[1], subject: fields[2])
        }
    }

    static func parseWorktrees(_ text: String) -> [GitWorktree] {
        text.components(separatedBy: "\0\0").compactMap { record in
            let values = record.components(separatedBy: "\0")
            guard let first = values.first, first.hasPrefix("worktree ") else { return nil }
            func attribute(_ name: String) -> String {
                values.first { $0.hasPrefix(name + " ") }.map { String($0.dropFirst(name.count + 1)) } ?? ""
            }
            return GitWorktree(path: String(first.dropFirst(9)), revision: attribute("HEAD"),
                               branch: attribute("branch"), isBare: values.contains("bare"),
                               locked: values.contains { $0 == "locked" || $0.hasPrefix("locked ") })
        }
    }

    static func parseRemotes(_ text: String) -> [GitRemote] {
        var urls: [String: (fetch: String, push: String)] = [:]
        for row in text.split(separator: "\n") {
            let values = row.split(separator: "\t", maxSplits: 1)
            guard values.count == 2 else { continue }
            let name = String(values[0])
            let value = String(values[1])
            if value.hasSuffix(" (fetch)") { urls[name, default: ("", "")].fetch = String(value.dropLast(8)) }
            if value.hasSuffix(" (push)") { urls[name, default: ("", "")].push = String(value.dropLast(7)) }
        }
        return urls.keys.sorted().compactMap { name in
            urls[name].map { GitRemote(name: name, fetchURL: $0.fetch, pushURL: $0.push) }
        }
    }

    static func parseFiles(_ text: String) -> [ChangedFile] {
        let fields = text.split(separator: "\0").map(String.init)
        var cursor = 0
        var files: [ChangedFile] = []
        while cursor + 1 < fields.count {
            let status = fields[cursor]
            let path = fields[cursor + 1]
            cursor += 2
            if (status.hasPrefix("R") || status.hasPrefix("C")), cursor < fields.count {
                files.append(ChangedFile(status: status, path: fields[cursor], originalPath: path))
                cursor += 1
            } else {
                files.append(ChangedFile(status: status, path: path, originalPath: nil))
            }
        }
        return files
    }
}

extension String {
    public var removingFinalNewline: String {
        hasSuffix("\n") ? String(dropLast()) : self
    }
}
