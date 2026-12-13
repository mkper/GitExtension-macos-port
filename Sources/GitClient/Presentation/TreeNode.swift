import Charts
import GitCore
import SwiftUI

struct TreeNode: Identifiable {
    let path: String
    let children: [TreeNode]?
    var id: String { path }
    var name: String { path.split(separator: "/").last.map(String.init) ?? path }

    static func nodes(_ paths: [String], parent: String = "") -> [TreeNode] {
        let groups = Dictionary(grouping: paths) { path in String(path.prefix { $0 != "/" }) }
        return groups.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { name in
            let path = parent + name
            let contents = groups[name, default: []].filter { $0 != name }
            let children = contents.isEmpty ? nil : nodes(contents.map { String($0.dropFirst(name.count + 1)) }, parent: path + "/")
            return TreeNode(path: path, children: children)
        }
    }
}
