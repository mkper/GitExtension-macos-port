import GitCore
import Foundation

extension Workspace {
    func trackingBranches(remote: GitRemote) {
        let prefix = "refs/remotes/" + remote.name + "/"
        let names = Set(status?.references.filter(\.isLocal).map(\.name) ?? [])
        let entries = (status?.references ?? []).filter { $0.isRemote && $0.id.hasPrefix(prefix) }.compactMap { ref in
            let name = String(ref.id.dropFirst(prefix.count))
            return names.contains(name) ? nil : BranchBatch.Entry(id: name, source: ref.id)
        }
        branchBatch = BranchBatch(kind: .create, entries: entries)
    }

    func mergedBranches() {
        guard let repository else { return }
        perform("Поиск слитых веток", refresh: false) {
            let checkedOut = Set(self.status?.worktrees.map(\.branch) ?? [])
            let output = try await repository.commands.text(["for-each-ref", "--merged=HEAD", "--format=%(refname)", "refs/heads"])
            let entries = output.split(separator: "\n").compactMap { ref in
                guard !checkedOut.contains(String(ref)) else { return nil as BranchBatch.Entry? }
                return BranchBatch.Entry(id: String(ref.dropFirst("refs/heads/".count)), source: nil)
            }
            self.branchBatch = BranchBatch(kind: .delete, entries: entries)
        }
    }

    func execute(_ entries: [BranchBatch.Entry], kind: BranchBatch.Kind) {
        guard let repository, !entries.isEmpty else { return }
        perform(kind == .create ? "Создание веток" : "Удаление веток") {
            if kind == .delete {
                _ = try await self.record(repository, ["branch", "-d", "--"] + entries.map(\.id))
                return
            }
            for entry in entries {
                guard let upstream = entry.source else { continue }
                _ = try await self.record(repository, ["branch", "--track", "--", entry.id, upstream])
            }
        }
    }
}
