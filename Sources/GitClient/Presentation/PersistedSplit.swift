import SwiftUI

struct PersistedSplit<Primary: View, Secondary: View>: View {
    var axis: Axis
    @Binding var fraction: Double
    var initial: Double
    var primaryMinimum: CGFloat
    var secondaryMinimum: CGFloat
    var primaryMaximum: CGFloat = .infinity
    var accessibilityID = "workspace.split"
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var secondary: () -> Secondary
    @GestureState private var dragOffset: CGFloat = 0
    @State private var hovered = false

    private let dividerSize: CGFloat = 9

    var body: some View {
        GeometryReader { geometry in
            let size = axis == .horizontal ? geometry.size.width : geometry.size.height
            let available = max(0, size - dividerSize)
            let first = position(in: available, offset: dragOffset)
            let last = max(0, available - first)
            let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                primary()
                    .frame(width: axis == .horizontal ? first : nil, height: axis == .vertical ? first : nil)
                    .clipped()
                divider(available: available)
                secondary()
                    .frame(width: axis == .horizontal ? last : nil, height: axis == .vertical ? last : nil)
                    .clipped()
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func position(in available: CGFloat, offset: CGFloat) -> CGFloat {
        let minimum = min(primaryMinimum, available * 0.5)
        let maximum = max(minimum, min(primaryMaximum, available - min(secondaryMinimum, available * 0.5)))
        let start = min(maximum, max(minimum, available * CGFloat(fraction)))
        return min(maximum, max(minimum, start + offset))
    }

    private func divider(available: CGFloat) -> some View {
        Rectangle()
            .fill(hovered ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.025))
            .overlay {
                Rectangle().fill(.separator)
                    .frame(width: axis == .horizontal ? 1 : nil, height: axis == .vertical ? 1 : nil)
            }
            .frame(width: axis == .horizontal ? dividerSize : nil, height: axis == .vertical ? dividerSize : nil)
            .contentShape(.rect)
            .onHover { hovered = $0 }
            .pointerStyle(axis == .horizontal ? .columnResize : .rowResize)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .updating($dragOffset) { value, offset, _ in offset = translation(value) }
                    .onEnded { move(by: translation($0), available: available) }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { fraction = initial })
            .focusable()
            .onKeyPress(keys: axis == .horizontal ? [.leftArrow, .rightArrow] : [.upArrow, .downArrow]) { key in
                move(by: (key.key == .leftArrow || key.key == .upArrow ? -0.05 : 0.05) * available, available: available)
                return .handled
            }
            .contextMenu {
                Button("Уменьшить панель") { move(by: -0.10 * available, available: available) }
                    .accessibilityIdentifier(accessibilityID + ".decrease")
                Button("Увеличить панель") { move(by: 0.10 * available, available: available) }
                Divider()
                Button("Сбросить размер панели") { fraction = initial }
            }
            .accessibilityIdentifier(accessibilityID)
            .accessibilityLabel("Размер панели")
            .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: move(by: 0.05 * available, available: available)
                case .decrement: move(by: -0.05 * available, available: available)
                @unknown default: break
                }
            }
    }

    private func translation(_ value: DragGesture.Value) -> CGFloat {
        axis == .horizontal ? value.translation.width : value.translation.height
    }

    private func move(by offset: CGFloat, available: CGFloat) {
        guard available > 0 else { return }
        fraction = Double(position(in: available, offset: offset) / available)
    }
}

#if DEBUG
#Preview {
    PersistedSplit(axis: .horizontal, fraction: .constant(0.38), initial: 0.38, primaryMinimum: 160, secondaryMinimum: 220) { Text("Files").frame(maxWidth: .infinity, maxHeight: .infinity) } secondary: { Text("Diff").frame(maxWidth: .infinity, maxHeight: .infinity) }.frame(width: 610, height: 220)
}
#endif
