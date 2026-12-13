import SwiftUI

extension Workspace {
    func split(_ key: String, default value: Double) -> Binding<Double> {
        Binding(get: { self.layout.fraction(key, default: value) },
                set: { self.layout.splitFractions[key] = min(0.9, max(0.1, $0)) })
    }
}
