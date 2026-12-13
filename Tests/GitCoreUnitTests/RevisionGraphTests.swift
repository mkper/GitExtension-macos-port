import Foundation
import Testing
@testable import GitCore

@Suite struct RevisionGraphTests {
    @Test func drawsLinearHistoryInOneLane() {
        let rows = RevisionGraph.rows([commit("tip", parents: ["middle"]),
                                       commit("middle", parents: ["root"]),
                                       commit("root")])

        #expect(rows.map(\.width) == [1, 1, 1])
        #expect(rows.map(\.column) == [0, 0, 0])
        #expect(rows.map { $0.before.count } == [0, 1, 1])
        #expect(rows.map { $0.after.count } == [1, 1, 0])
        #expect(Set(rows.map(\.color)).count == 1)
    }

    @Test func splitsAndRejoinsBranches() throws {
        let rows = RevisionGraph.rows([commit("merge", parents: ["main", "feature"]),
                                       commit("main", parents: ["root"]),
                                       commit("feature", parents: ["root"]),
                                       commit("root")])
        let merge = try #require(rows.first)
        let feature = try #require(rows.dropFirst(2).first)

        #expect(rows.count == 4)
        #expect(rows.map(\.column) == [0, 0, 1, 0])
        #expect(merge.after.map(\.end) == [0, 1])
        #expect(Set(merge.after.map(\.color)).count == 2)
        #expect(feature.after.contains { $0.start == 1 && $0.end == 0 })
        #expect(rows.last?.after.isEmpty == true)
    }

    @Test func handlesEmptyHistoryAndParentsOutsideTheLoadedRange() throws {
        #expect(RevisionGraph.rows([]).isEmpty)

        let rows = RevisionGraph.rows([commit("tip", parents: ["outside"]), commit("independent")])
        let tip = try #require(rows.first)

        #expect(rows.map(\.width) == [1, 1])
        #expect(tip.after.isEmpty)
        #expect(rows.last?.before.isEmpty == true)
    }

    private func commit(_ id: String, parents: [String] = []) -> Commit {
        Commit(id: id, parents: parents, author: "Fixture", email: "fixture@example.test",
               date: Date(timeIntervalSince1970: 0), subject: id, decorations: [])
    }
}
