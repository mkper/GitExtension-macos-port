import Foundation

public enum ConflictStage: Int, CaseIterable, Sendable {
    case ancestor = 1, current, incoming
}
