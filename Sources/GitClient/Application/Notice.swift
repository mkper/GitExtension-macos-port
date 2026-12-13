import Foundation
import GitCore
import Observation

struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}
