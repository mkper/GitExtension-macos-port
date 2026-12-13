import Charts
import GitCore
import SwiftUI

struct StatisticsView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let repository: (any RepositoryAccess)?
    @State private var figures: [Contributor] = []
    @State private var impacts: [AuthorImpact] = []
    @State private var note = ""
    @State private var mode = "Авторы"
    @State private var limit = 20
    @State private var from = ""
    @State private var to = "HEAD"
    @State private var report = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Отчёт", selection: $mode) {
                    Text("Авторы").tag("Авторы")
                    Text("Изменения").tag("Изменения")
                    Text("Крупные файлы").tag("Крупные файлы")
                    Text("Заметки к релизу").tag("Заметки к релизу")
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 485)
                Spacer()
                if mode == "Авторы" || mode == "Изменения" { Stepper("Первые \(limit)", value: $limit, in: 5...60, step: 5) }
            }
            .padding(12)
            Divider()
            if mode == "Авторы" {
                authors
            } else if mode == "Изменения" {
                impactChart
            } else if mode == "Крупные файлы" {
                PlainCode(text: report.isEmpty ? language.text("Чтение размеров объектов Git…") : report)
            } else {
                HStack {
                    TextField("От тега или коммита", text: $from)
                    TextField("До тега или коммита", text: $to)
                    Button("Сформировать") { Task { await generateReport() } }.buttonStyle(.borderedProminent)
                        .disabled(from.isEmpty || to.isEmpty)
                }
                .padding(12)
                PlainCode(text: report)
            }
        }
        .task(id: [repository?.root.path ?? "", mode]) {
            guard let repository else { return }
            report = ""
            do {
                if mode == "Авторы" {
                    let result = try await repository.commands.text(["shortlog", "-sne", "--all"])
                    if Task.isCancelled { return }
                    figures = result.split(separator: "\n").compactMap {
                        let fields = $0.split(separator: "\t", maxSplits: 1)
                        guard fields.count == 2, let value = Int(fields[0].trimmingCharacters(in: .whitespaces)) else { return nil }
                        return Contributor(name: String(fields[1]), total: value)
                    }
                    note = ""
                } else if mode == "Изменения" {
                    let impact = try await repository.impact()
                    if !Task.isCancelled { impacts = impact; note = "" }
                } else if mode == "Крупные файлы" {
                    let files = try await repository.largestBlobs(limit: 100)
                    if !Task.isCancelled {
                        report = files.map { file in
                            let size = ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file)
                            return size + "\t" + file.id.prefix(10) + "\t" + (file.path ?? "—")
                        }.joined(separator: "\n").nonEmpty ?? language.text("В базе Git нет файлов.")
                    }
                }
            } catch {
                if !Task.isCancelled { note = language.message(error); report = language.message(error) }
            }
        }
    }

    @ViewBuilder private var authors: some View {
        if figures.isEmpty {
            ContentUnavailableView("Нет данных", systemImage: "chart.bar.xaxis", description: Text(language.text(note)))
        } else {
            ScrollView {
                Chart(Array(figures.prefix(limit))) { figure in
                    BarMark(x: .value("Коммиты", figure.total), y: .value("Автор", figure.name))
                        .foregroundStyle(Color.accentColor.gradient)
                        .annotation(position: .trailing) { Text(figure.total.formatted()).font(.caption.monospacedDigit()) }
                }
                .chartXAxisLabel("Коммиты")
                .frame(minHeight: max(150, CGFloat(min(limit, figures.count)) * 30))
                .padding(24)
            }
        }
    }

    @ViewBuilder private var impactChart: some View {
        if impacts.isEmpty {
            ContentUnavailableView("Нет данных", systemImage: "chart.bar.xaxis", description: Text(language.text(note)))
        } else {
            ScrollView {
                Chart(Array(impacts.prefix(limit))) { figure in
                    let author = figure.name + " · " + figure.id
                    BarMark(x: .value("Удалено", -figure.deletions), y: .value("Автор", author))
                        .foregroundStyle(by: .value("Изменения", "Удалено"))
                    BarMark(x: .value("Добавлено", figure.additions), y: .value("Автор", author))
                        .foregroundStyle(by: .value("Изменения", "Добавлено"))
                }
                .chartForegroundStyleScale(["Удалено": Color.red, "Добавлено": Color.green])
                .chartXAxisLabel("Строки")
                .frame(minHeight: max(170, CGFloat(min(limit, impacts.count)) * 34))
                .padding(24)
            }
        }
    }

    private func generateReport() async {
        guard let repository else { return }
        do {
            let first = try await repository.commands.verifyRevision(from)
            let last = try await repository.commands.verifyRevision(to)
            report = try await repository.commands.text(["log", "--no-merges", "--format=- %s (%h, %an)", first + ".." + last])
        } catch { report = language.message(error) }
    }
}

#if DEBUG
#Preview {
    StatisticsView(repository: PreviewFixtures.repository).frame(width: 780, height: 530)
}
#endif
