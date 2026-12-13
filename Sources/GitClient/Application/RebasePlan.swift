import Foundation
import GitCore
import Observation

struct RebasePlan: Identifiable {
    let id = UUID()
    let base: String?
    let head: String
    var rows: [RebaseRow]
    var mergeTodo: [String]? = nil
}
