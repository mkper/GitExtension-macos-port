import AppKit
import GitCore
import SwiftUI

struct HistoryView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    @Bindable var workspace: Workspace
    @AppStorage("historyGraphVisible") private var graphVisible = true
    @AppStorage("compactHistoryRows") private var compactRows = false
    private var query: String { workspace.layout.historyQuery }
    private var showFilters: Bool { workspace.layout.historyFiltersVisible }

    private var visibleRows: [Row] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let commits = workspace.commits
        let graph = workspace.graph
        return commits.enumerated().compactMap { index, commit in
            guard value.isEmpty || [commit.id, commit.subject, commit.author, commit.email,
                                    commit.decorations.joined(separator: " ")].contains(where: {
                $0.localizedStandardContains(value)
            }) else { return nil }
            return Row(commit: commit, graph: graph.indices.contains(index) ? graph[index] : nil, position: index)
        }
    }

    var body: some View {
        if let repository = workspace.repository {
            VStack(spacing: 0) {
                searchBar
                if showFilters { filters }
                Divider()
                PersistedSplit(axis: .vertical, fraction: workspace.split("history.details", default: 0.53),
                               initial: 0.53, primaryMinimum: 125, secondaryMinimum: 200,
                               accessibilityID: "history.split") {
                    revisionList
                } secondary: {
                    if let commit = visibleRows.first(where: { $0.id == workspace.selectedCommit })?.commit {
                        CommitInspector(workspace: workspace, repository: repository, commit: commit)

                    } else {
                        ContentUnavailableView("Выберите коммит", systemImage: "point.3.connected.trianglepath.dotted")
                            .frame(minHeight: 130)
                    }
                }
            }
            .onChange(of: query) { _, _ in
                if !visibleRows.contains(where: { $0.id == workspace.selectedCommit }), let row = visibleRows.first {
                    workspace.selectedCommit = row.id
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Поиск по истории", text: $workspace.layout.historyQuery)
                    .accessibilityIdentifier("history.search")
                    .textFieldStyle(.plain)
                    .onSubmit {
                        if let row = visibleRows.first, !query.isEmpty {
                            workspace.selectedCommit = row.id
                        } else if !query.isEmpty { workspace.navigateTo(query) }
                    }
                if !query.isEmpty {
                    Button { workspace.layout.historyQuery = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel("Очистить поиск")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 29)
            .background(.quaternary.opacity(0.58), in: RoundedRectangle(cornerRadius: 7))
            .frame(maxWidth: 370)

            Button {
                workspace.layout.historyFiltersVisible.toggle()
            } label: {
                Label("Фильтры", systemImage: "line.3.horizontal.decrease")
                    .foregroundStyle(showFilters ? Color.accentColor : Color.primary)
            }
            .buttonStyle(.bordered)
            Button {
                workspace.prompt = Prompt("Перейти к ревизии", "Введите ссылку, тег или хеш коммита.", label: "Перейти",
                                          fields: [.init("revision", "Ревизия")]) { fields in
                    if let ref = fields["revision"] { workspace.layout.historyQuery = ""; workspace.navigateTo(ref) }
                }
            } label: { Label("Перейти", systemImage: "arrow.turn.down.right") }
            .buttonStyle(.bordered)
            Spacer()
            if workspace.progress { ProgressView().controlSize(.small) }
            Text("Коммиты: \(visibleRows.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var filters: some View {
        HStack {
            TextField("Автор", text: $workspace.filter.author)
            TextField("Сообщение", text: $workspace.filter.message)
            TextField("Путь", text: $workspace.filter.path)
            TextField("Текст в diff", text: $workspace.filter.contents)
            Toggle("Первый родитель", isOn: $workspace.filter.firstParent)
            Toggle("С reflog", isOn: $workspace.filter.includeReflog)
            Button("Применить") { Task { await workspace.reloadHistory() } }
                .buttonStyle(.borderedProminent)
            Button("Сбросить") {
                let ref = workspace.filter.ref
                let reflog = workspace.filter.includeReflog
                workspace.filter = HistoryFilter()
                workspace.filter.ref = ref
                workspace.filter.includeReflog = reflog
                Task { await workspace.reloadHistory() }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var revisionList: some View {
        let rows = visibleRows
        let columns = workspace.graph.map(\.width).max() ?? 1
        let graphWidth = CGFloat(max(50, min(175, columns * 13 + 14)))
        let laneSpacing = (graphWidth - 12) / CGFloat(max(columns, 3))
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                if graphVisible { Text("Граф").frame(width: graphWidth, alignment: .leading) }
                Text("Коммит").frame(maxWidth: .infinity, alignment: .leading)
                Text("Автор").frame(width: 110, alignment: .leading)
                Text("Дата").frame(width: 91, alignment: .leading)
                Text("Хеш").frame(width: 70, alignment: .leading)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 15)
            .frame(height: 27)
            .background(.quaternary.opacity(0.44))
            Divider()
            if rows.isEmpty {
                ContentUnavailableView(workspace.progress ? "Загрузка истории…" : query.isEmpty ? "История пуста" : "Коммиты не найдены",
                                       systemImage: query.isEmpty ? "clock" : "magnifyingglass")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { row in
                                revisionRow(row, graphWidth: graphWidth, laneSpacing: laneSpacing)
                                    .id(row.id)
                            }
                            if query.isEmpty, workspace.commits.count == workspace.limit {
                                Button("Загрузить ещё коммиты") {
                                    workspace.limit += 300
                                    Task { await workspace.reloadHistory() }
                                }
                                .padding(10)
                            }
                        }
                    }
                    .onChange(of: workspace.selectedCommit) { _, selected in
                        if let selected { proxy.scrollTo(selected) }
                    }
                    .onKeyPress(.downArrow) { moveSelection(1, in: rows); return .handled }
                    .onKeyPress(.upArrow) { moveSelection(-1, in: rows); return .handled }
                    .focusable()
                    .focusEffectDisabled()
                }
            }
        }
    }

    private func moveSelection(_ offset: Int, in rows: [Row]) {
        let selected = rows.firstIndex { $0.id == workspace.selectedCommit }
        let index = (selected ?? (offset > 0 ? -1 : rows.count)) + offset
        if rows.indices.contains(index) { workspace.selectedCommit = rows[index].id }
    }

    private func revisionRow(_ row: Row, graphWidth: CGFloat, laneSpacing: CGFloat) -> some View {
        let commit = row.commit
        let isSelected = workspace.selectedCommit == commit.id
        return HStack(spacing: 10) {
            if graphVisible {
                Group {
                    if let graph = row.graph {
                        GraphCell(row: graph, spacing: laneSpacing, isolated: !query.isEmpty)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: graphWidth)
                .accessibilityHidden(true)
            }
            HStack(spacing: 6) {
                if workspace.comparisonBase == commit.id {
                    Image(systemName: "pin.fill").foregroundStyle(.orange)
                }
                ForEach(Array(commit.decorations.prefix(3)), id: \.self) { decoration in
                    RefBadge(label: decoration)
                }
                Text(commit.subject.isEmpty ? language.text("(Без сообщения)") : commit.subject)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .help(commit.subject)
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(commit.author).lineLimit(1).frame(width: 110, alignment: .leading)
            Text(commit.date, format: .dateTime.day().month(.abbreviated).year(.twoDigits))
                .lineLimit(1).frame(width: 91, alignment: .leading)
            Text(commit.shortID).monospaced().frame(width: 70, alignment: .leading)
        }
        .font(.caption)
        .padding(.horizontal, 15)
        .frame(height: compactRows ? 25 : 33)
        .background(isSelected ? Color.accentColor.opacity(0.17) : row.position.isMultiple(of: 2) ? .clear : Color.primary.opacity(0.027))
        .overlay(alignment: .leading) {
            if isSelected { Rectangle().fill(Color.accentColor).frame(width: 2) }
        }
        .contentShape(.rect)
        .onTapGesture {
            if NSEvent.modifierFlags.contains(.shift), let previous = workspace.selectedCommit, previous != commit.id {
                workspace.comparisonBase = previous
            }
            workspace.selectedCommit = commit.id
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction { workspace.selectedCommit = commit.id }
        .contextMenu { CommitMenu(workspace: workspace, commit: commit) }
    }
}

#if DEBUG
#Preview {
    HistoryView(workspace: PreviewFixtures.workspace()).frame(width: 930, height: 690)
}
#endif
