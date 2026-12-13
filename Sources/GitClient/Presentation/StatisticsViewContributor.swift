import Charts
import GitCore
import SwiftUI

extension StatisticsView {
    struct Contributor: Identifiable {
        let name: String
        let total: Int
        var id: String { name }
    }
}
