import AppKit
import SwiftUI

struct SettingsView: View {
    @AppStorage("gitExecutable") private var gitPath = "/usr/bin/git"
    @AppStorage("historyLimit") private var historyLimit = 300
    @AppStorage("fetchSeconds") private var fetchSeconds = 0
    @AppStorage("autoRefresh") private var autoRefresh = true
    @AppStorage("diffFontSize") private var diffFontSize = 12.0
    @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.russian
    @AppStorage("historyGraphVisible") private var historyGraphVisible = true
    @AppStorage("compactHistoryRows") private var compactHistoryRows = false
    @AppStorage("navigationShortcuts") private var navigationShortcuts = NavigationShortcuts.command
    @AppStorage("appearance") private var appearance = "system"

    var languageOverride: InterfaceLanguage?

    var body: some View {
        Form {
            Section("Git") {
                TextField("Исполняемый файл", text: $gitPath)
                Stepper("Коммитов при открытии   \(historyLimit)", value: $historyLimit, in: 100...10000, step: 100)
                Toggle("Автообновление локальных изменений", isOn: $autoRefresh)
                Picker("Фоновый Fetch", selection: $fetchSeconds) {
                    Text("Выключен").tag(0)
                    Text("Каждые 5 мин").tag(300)
                    Text("Каждые 15 мин").tag(900)
                }
            }
            Section("Внешний вид") {
                Picker("Язык приложения", selection: $interfaceLanguage) {
                    Text(verbatim: "Русский").tag(InterfaceLanguage.russian)
                    Text(verbatim: "English").tag(InterfaceLanguage.english)
                }
                .accessibilityIdentifier("settings.language")
                Picker("Оформление", selection: $appearance) {
                    Text("Системное").tag("system")
                    Text("Светлое").tag("light")
                    Text("Тёмное").tag("dark")
                }
                Stepper("Размер шрифта в diff   \(Int(diffFontSize))", value: $diffFontSize, in: 10...24)
            }
            Section("История и навигация") {
                Toggle("Показывать граф истории", isOn: $historyGraphVisible)
                Toggle("Компактные строки истории", isOn: $compactHistoryRows)
                Picker("Клавиши разделов", selection: $navigationShortcuts) {
                    ForEach(NavigationShortcuts.allCases, id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
            }
        }
        .environment(\.locale, (languageOverride ?? interfaceLanguage).locale)
        .formStyle(.grouped)
        .padding()
    }
}

#if DEBUG
#Preview {
    SettingsView().frame(width: 560, height: 500)
}
#endif
