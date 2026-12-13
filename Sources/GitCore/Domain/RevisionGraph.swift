import Foundation

public enum RevisionGraph {
    public static func rows(_ commits: [Commit]) -> [GraphRow] {
        let visible = Set(commits.map(\.id))
        var lanes: [Lane] = []
        var color = 0
        return commits.map { commit in
            let existing = lanes.firstIndex { $0.commit == commit.id }
            if existing == nil {
                lanes.append(Lane(commit: commit.id, color: color))
                color += 1
            }
            let previous = lanes
            let column = existing ?? lanes.count - 1
            let active = lanes.remove(at: column)
            var insertion = column
            for (index, parent) in commit.parents.enumerated()
            where visible.contains(parent) && !lanes.contains(where: { $0.commit == parent }) {
                let laneColor = index == 0 ? active.color : color
                lanes.insert(Lane(commit: parent, color: laneColor), at: insertion)
                if index > 0 { color += 1 }
                insertion += 1
            }
            let before = previous.enumerated().compactMap { index, lane -> GraphRow.Edge? in
                guard lane.commit != commit.id || existing != nil else { return nil }
                return GraphRow.Edge(start: index, end: index, color: lane.color)
            }
            let after = lanes.enumerated().flatMap { index, lane -> [GraphRow.Edge] in
                var edges: [GraphRow.Edge] = []
                if let start = previous.firstIndex(where: { $0.commit == lane.commit }) {
                    edges.append(.init(start: start, end: index, color: lane.color))
                }
                if commit.parents.contains(lane.commit) {
                    edges.append(.init(start: column, end: index, color: lane.color))
                }
                return edges
            }
            return GraphRow(column: column, color: active.color, before: before, after: after,
                            width: max(previous.count, lanes.count))
        }
    }
}
