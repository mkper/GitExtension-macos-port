import AppKit
import GitCore
import SwiftUI

extension HistoryView {
    struct Row: Identifiable {
        let commit: Commit
        let graph: GraphRow?
        let position: Int
        var id: String { commit.id }
    }
}
