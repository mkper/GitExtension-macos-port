import GitCore
import SwiftUI

struct ConflictEditor: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    private enum Tab: String, CaseIterable {
        case blocks = "Блоки"
        case result = "Результат"
        case versions = "Версии файла"
    }

    @Environment(\.dismiss) private var dismiss
    let workspace: Workspace
    let repository: any RepositoryAccess
    let change: Change
    @State private var conflict: ConflictFile?
    @State private var tab: Tab = .blocks
    @State private var resolutions: [Int: ConflictDocument.Resolution] = [:]
    @State private var selected = 0
    @State private var wholeDraft: String?
    @State private var pendingStage: ConflictStage?
    @State private var confirmVersion = false
    @State private var confirmReturnToBlocks = false
    @State private var refresh = 0
    @State private var loading = true
    @State private var failure = ""

    private var labels: ConflictLabels { ConflictLabels(context: conflict?.context ?? .other) }
    private var blocks: [ConflictDocument.Block] { conflict?.document?.blocks ?? [] }
    private var activeBlock: ConflictDocument.Block? { blocks.indices.contains(selected) ? blocks[selected] : nil }
    private var unresolved: Int { blocks.count - resolutions.count }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let conflict {
                switch tab {
                case .blocks: blockEditor
                case .result: resultEditor(conflict)
                case .versions: versionBrowser(conflict)
                }
            } else if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Конфликт недоступен", systemImage: "exclamationmark.triangle")
            }
            Divider()
            footer
        }
        .frame(minWidth: 780, idealWidth: 1030, maxWidth: 1150, minHeight: 490, idealHeight: 650, maxHeight: 760)
        .interactiveDismissDisabled(workspace.busy != nil)
        .task(id: refresh) { await load() }
        .confirmationDialog("Взять версию целиком?", isPresented: $confirmVersion, titleVisibility: .visible,
                            presenting: pendingStage) { stage in
            let deleted = conflict?.versions[stage] == nil
            Button(deleted ? "Удалить файл и разрешить конфликт" : "Заменить файл и разрешить конфликт", role: .destructive) {
                selectVersion(stage)
            }
            Button("Отмена", role: .cancel) {}
        } message: { stage in
            Text(language.text(labels.title(stage)) + " · " + change.path)
        }
        .alert("Вернуться к блокам?", isPresented: $confirmReturnToBlocks) {
            Button("Отмена", role: .cancel) {}
            Button("Сбросить правки файла", role: .destructive) {
                wholeDraft = nil
                tab = .blocks
            }
        } message: {
            Text("Ручные правки всего файла будут сброшены. Решения по блокам сохранятся.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.merge").font(.title2).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Разрешение конфликта").font(.headline)
                Text(change.path).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Text(LocalizedStringKey(labels.operation)).font(.caption.weight(.medium))
                .padding(.vertical, 4).padding(.horizontal, 8)
                .background(.quaternary, in: Capsule())
            Spacer()
            if let conflict {
                Picker("Представление", selection: Binding(get: { tab }, set: { next in
                    if next == .blocks, wholeDraft != nil { confirmReturnToBlocks = true }
                    else { tab = next }
                })) {
                    if !blocks.isEmpty { Text(LocalizedStringKey(Tab.blocks.rawValue)).tag(Tab.blocks) }
                    if conflict.text != nil { Text(LocalizedStringKey(Tab.result.rawValue)).tag(Tab.result) }
                    Text(LocalizedStringKey(Tab.versions.rawValue)).tag(Tab.versions)
                }
                .pickerStyle(.segmented).labelsHidden()
                .fixedSize()
            }
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 13)
    }

    @ViewBuilder private var blockEditor: some View {
        if let block = activeBlock {
            VStack(spacing: 0) {
                blockNavigation(block)
                Divider()
                VSplitView {
                    HSplitView {
                        blockSource(.current, block: block)
                        if block.ancestor != nil { blockSource(.ancestor, block: block) }
                        blockSource(.incoming, block: block)
                    }
                    .frame(minHeight: 150, idealHeight: 260)
                    blockResult(block)
                        .frame(minHeight: 135, idealHeight: 215)
                }
            }
        }
    }

    private func blockNavigation(_ block: ConflictDocument.Block) -> some View {
        HStack(spacing: 8) {
            Button { selected -= 1 } label: { Image(systemName: "chevron.left") }
                .help("Предыдущий блок").accessibilityLabel("Предыдущий блок")
                .disabled(selected == 0)
            Picker("Блок", selection: $selected) {
                ForEach(blocks) { block in
                    let state = resolutions[block.id] == nil ? "Не решён" : "Решён"
                    Text("Блок \(block.id + 1) из \(blocks.count) · \(language.text(state))").tag(block.id)
                }
            }
            .labelsHidden().fixedSize()
            Button { selected += 1 } label: { Image(systemName: "chevron.right") }
                .help("Следующий блок").accessibilityLabel("Следующий блок")
                .accessibilityIdentifier("conflict.next")
                .disabled(selected + 1 == blocks.count)
            Text("Строка \(block.line)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()
            if unresolved > 0 {
                Text("Осталось блоков: \(unresolved)").font(.caption).foregroundStyle(.secondary)
                Button("К нерешённому") {
                    selected = blocks.dropFirst(selected + 1).first { resolutions[$0.id] == nil }?.id
                        ?? blocks.first { resolutions[$0.id] == nil }?.id ?? selected
                }
            } else {
                Label("Все блоки разрешены", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(.green)
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 15)
        .padding(.vertical, 9)
    }

    private func blockSource(_ stage: ConflictStage, block: ConflictDocument.Block) -> some View {
        let choice = resolution(for: stage)
        let applied = resolutions[block.id] == choice
        return SourcePane(title: labels.title(stage), text: block.text(for: choice), missing: "Нет текста") {
            Button(applied ? "Выбрано" : "Взять") { resolutions[block.id] = choice }
                .buttonStyle(.bordered)
                .tint(applied ? Color.accentColor : Color.primary)
                .disabled(applied)
                .accessibilityIdentifier("conflict.take." + String(stage.rawValue))
        }
        .frame(minWidth: 235, maxWidth: .infinity, maxHeight: .infinity)
    }

    private func blockResult(_ block: ConflictDocument.Block) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label("Результат блока", systemImage: resolutions[block.id] == nil ? "square.and.pencil" : "checkmark.circle")
                    .font(.callout.weight(.semibold))
                Spacer()
                Menu("Взять обе стороны") {
                    Button("Текущая, затем входящая") { resolutions[block.id] = .currentThenIncoming }
                    Button("Входящая, затем текущая") { resolutions[block.id] = .incomingThenCurrent }
                }
                Button("Убрать блок") { resolutions[block.id] = .custom("") }
                Button("Сбросить блок") { resolutions[block.id] = nil }
                    .disabled(resolutions[block.id] == nil)
            }
            .controlSize(.small)
            .padding(.horizontal, 12)
            .frame(height: 39)
            .background(.bar)
            Divider()
            ZStack(alignment: .topLeading) {
                editable(text: Binding {
                    if case .custom(let value) = resolutions[block.id] { return value }
                    return resolutions[block.id].flatMap { block.text(for: $0) } ?? ""
                } set: { resolutions[block.id] = .custom($0) }, title: "Результат блока")
                if resolutions[block.id] == nil {
                    Text("Выберите сторону или введите решение.")
                        .font(.callout).foregroundStyle(.tertiary)
                        .padding(.init(top: 10, leading: 13, bottom: 0, trailing: 0))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func resultEditor(_ conflict: ConflictFile) -> some View {
        VStack(spacing: 0) {
            if conflict.document?.hasMalformedMarkers == true || wholeDraft != nil {
                HStack {
                    if wholeDraft != nil {
                        Label("Результат отредактирован вручную", systemImage: "square.and.pencil")
                        Spacer()
                        Button(LocalizedStringKey(blocks.isEmpty ? "Вернуть исходный файл" : "Вернуть результат блоков")) { wholeDraft = nil }
                    } else {
                        Label("Исправьте неполные или вложенные маркеры вручную.", systemImage: "exclamationmark.triangle")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 14).frame(height: 36)
                .background(.bar)
                Divider()
            }
            editable(text: Binding {
                wholeDraft ?? conflict.document?.render(resolutions) ?? ""
            } set: {
                let generated = conflict.document?.render(resolutions) ?? ""
                wholeDraft = $0.utf8.elementsEqual(generated.utf8) ? nil : $0
            }, title: "Результат для всего файла")
        }
    }

    private func versionBrowser(_ conflict: ConflictFile) -> some View {
        VStack(spacing: 0) {
            if let issue = conflict.workingFileIssue {
                Label(language.text(issue), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                Divider()
            }
            HSplitView {
                ForEach(ConflictStage.allCases, id: \.self) { stage in
                    FullVersion(repository: repository, conflict: conflict, stage: stage, title: labels.title(stage)) {
                        pendingStage = stage
                        confirmVersion = true
                    }
                    .id(refresh)
                    .frame(minWidth: 235, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !failure.isEmpty {
                Label(failure, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.red).textSelection(.enabled)
            }
            HStack {
                if workspace.busy != nil {
                    ProgressView().controlSize(.small)
                    Text("Сохраняю решение…").font(.caption).foregroundStyle(.secondary)
                } else if let conflict, markersRemain(conflict), tab != .versions {
                    Label("В результате остались маркеры конфликта", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
                Spacer()
                if !failure.isEmpty {
                    Button("Перечитать файл") { refresh += 1 }.disabled(workspace.busy != nil)
                }
                Button("Закрыть") { dismiss() }.keyboardShortcut(.cancelAction).disabled(workspace.busy != nil)
                if let conflict, conflict.text != nil, tab != .versions {
                    Button("Сохранить и добавить в индекс") { save(conflict) }
                        .accessibilityIdentifier("conflict.save")
                        .buttonStyle(.borderedProminent)
                        .disabled(workspace.busy != nil || markersRemain(conflict) || (tab == .blocks && unresolved > 0))
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func editable(text: Binding<String>, title: String) -> some View {
        TextEditor(text: text)
            .font(.system(.body, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(7)
            .accessibilityLabel(title)
    }

    private func resolution(for stage: ConflictStage) -> ConflictDocument.Resolution {
        switch stage {
        case .current: .current
        case .ancestor: .ancestor
        case .incoming: .incoming
        }
    }

    private func markersRemain(_ conflict: ConflictFile) -> Bool {
        if tab == .blocks {
            return resolutions.contains { _, resolution in
                guard case .custom(let text) = resolution else { return false }
                return ConflictDocument.containsMarkers(in: text, markerSize: conflict.markerSize)
            }
        }
        let text = wholeDraft ?? conflict.document?.render(resolutions) ?? ""
        return ConflictDocument.containsMarkers(in: text, markerSize: conflict.markerSize)
    }

    private func load() async {
        loading = true
        failure = ""
        do {
            let file = try await repository.conflictFile(at: change.path)
            guard !Task.isCancelled else { return }
            conflict = file
            resolutions = [:]
            wholeDraft = nil
            selected = 0
            tab = file.document?.blocks.isEmpty == false ? .blocks : file.text == nil ? .versions : .result
        } catch {
            if !Task.isCancelled { failure = language.message(error) }
        }
        if !Task.isCancelled { loading = false }
    }

    private func save(_ conflict: ConflictFile) {
        let text = (tab == .result ? wholeDraft : nil) ?? conflict.document?.render(resolutions) ?? ""
        save { try await repository.resolveConflict(conflict, with: text) }
    }

    private func selectVersion(_ stage: ConflictStage) {
        guard let conflict else { return }
        save { try await repository.resolveConflict(conflict, taking: stage) }
    }

    private func save(_ resolve: @escaping () async throws -> Void) {
        failure = ""
        workspace.perform("Разрешение конфликта") {
            do {
                try await resolve()
                dismiss()
            } catch {
                if !Task.isCancelled { failure = language.message(error) }
            }
        }
    }
}

#if DEBUG
#Preview {
    ConflictEditor(workspace: PreviewFixtures.workspace(), repository: PreviewFixtures.repository, change: PreviewRepository.conflictChange)
}
#endif
