import GitCore
import SwiftUI

struct BranchBatch: Identifiable {
    enum Kind { case create, delete }
    let id = UUID()
    let kind: Kind
    let entries: [Entry]
    var title: String { kind == .create ? "Создать отслеживаемые ветки" : "Удалить слитые ветки" }
}
