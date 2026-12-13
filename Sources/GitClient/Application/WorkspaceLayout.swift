import Foundation
import GitCore

struct WorkspaceLayout: Codable, Equatable {
    var page: Page = .history
    var selectedCommit: String?
    var comparisonBase: String?
    var historyFilter = HistoryFilter()
    var historyQuery = ""
    var historyFiltersVisible = false
    var inspectorTab = "Diff"
    var sidebarVisible = true
    var sidebarWidth = 230.0
    var sidebarDisclosures: [String: Bool]?
    var splitFractions: [String: Double] = [:]

    func fraction(_ key: String, default value: Double) -> Double {
        let stored = splitFractions[key, default: value]
        return stored.isFinite ? min(0.9, max(0.1, stored)) : value
    }
}
