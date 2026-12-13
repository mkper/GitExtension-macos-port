import GitCore
import SwiftUI

struct ConflictLabels {
    let context: ConflictContext

    var operation: String {
        switch context {
        case .merge: "Merge"
        case .rebase, .mergeDuringRebase: "Rebase"
        case .other: "Конфликт Git"
        }
    }

    func title(_ stage: ConflictStage) -> String {
        switch (context, stage) {
        case (.rebase, .current), (.mergeDuringRebase, .current): "Текущее состояние rebase"
        case (.rebase, .incoming): "Переносимый коммит"
        case (.mergeDuringRebase, .incoming): "Входящая сторона слияния"
        case (.merge, .current): "Текущая ветка"
        case (.merge, .incoming): "Вливаемая ветка"
        case (_, .ancestor): "Исходная версия"
        case (_, .current): "Текущая версия"
        case (_, .incoming): "Входящая версия"
        }
    }
}
