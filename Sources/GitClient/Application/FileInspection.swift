import Foundation
import GitCore
import Observation

struct FileInspection: Identifiable {
    let id = UUID()
    let revision: String
    let path: String
}
