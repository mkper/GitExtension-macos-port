import Foundation
import GitCore
import Observation

struct PromptField: Identifiable {
    let id: String
    let label: String
    let placeholder: String
    var value: String
    let required: Bool
    let multiline: Bool

    init(_ id: String, _ label: String, value: String = "", placeholder: String = "",
         required: Bool = true, multiline: Bool = false) {
        self.id = id
        self.label = label
        self.placeholder = placeholder
        self.value = value
        self.required = required
        self.multiline = multiline
    }
}
