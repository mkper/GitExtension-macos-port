import Foundation
import GitCore
import Observation

struct Prompt: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let label: String
    let destructive: Bool
    var fields: [PromptField]
    let submit: ([String: String]) -> Void

    init(_ title: String, _ detail: String, label: String = "Выполнить", destructive: Bool = false,
         fields: [PromptField] = [], submit: @escaping ([String: String]) -> Void) {
        self.title = title
        self.detail = detail
        self.label = label
        self.destructive = destructive
        self.fields = fields
        self.submit = submit
    }
}
