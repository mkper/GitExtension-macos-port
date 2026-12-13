import Foundation
import GitCore
import Observation

enum Page: Codable, Hashable {
    case history, working, reflog, stashes, remotes, worktrees, submodules, references, console, statistics, github
    case reference(String)

    var title: String {
        switch self {
        case .history: "История"
        case .working: "Изменения"
        case .reflog: "Журнал ссылок"
        case .stashes: "Отложения"
        case .remotes: "Удалённые репозитории"
        case .worktrees: "Рабочие деревья"
        case .submodules: "Подмодули"
        case .references: "Ветки и теги"
        case .console: "Консоль Git"
        case .statistics: "Статистика"
        case .github: "GitHub"
        case .reference(let name): name
        }
    }

    var icon: String {
        switch self {
        case .history: "point.3.connected.trianglepath.dotted"
        case .working: "square.and.pencil"
        case .reflog: "clock.arrow.circlepath"
        case .stashes: "archivebox"
        case .remotes: "network"
        case .worktrees: "rectangle.stack"
        case .submodules: "shippingbox"
        case .references, .reference: "arrow.triangle.branch"
        case .console: "terminal"
        case .statistics: "chart.bar.xaxis"
        case .github: "arrow.triangle.pull"
        }
    }
}
