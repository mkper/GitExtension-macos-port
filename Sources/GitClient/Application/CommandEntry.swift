import Foundation
import GitCore
import Observation

struct CommandEntry: Identifiable {
    let id = UUID()
    let date = Date.now
    let args: [String]
    let isGit: Bool
    let output: String
    let failed: Bool
}
