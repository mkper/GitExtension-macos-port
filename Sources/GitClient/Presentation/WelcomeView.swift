import GitCore
import SwiftUI
import UniformTypeIdentifiers

struct WelcomeView: View {
    let workspace: Workspace
    @Environment(\.locale) private var locale
    @State private var dropTarget = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 26)
                        .fill(.linearGradient(colors: [.accentColor, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 88, height: 88)
                        .shadow(color: .accentColor.opacity(0.25), radius: 18, y: 8)
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
                Text("Git для macOS")
                    .font(.system(size: 42, weight: .bold))
                    .padding(.top, 26)
                Text("Откройте рабочую папку, чтобы просмотреть историю и внести изменения.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 340, alignment: .leading)
                    .padding(.top, 10)
                VStack(alignment: .leading, spacing: 12) {
                    Button { workspace.openFolder() } label: { Label(InterfaceLanguage.translate("Открыть репозиторий…", locale: locale), systemImage: "folder") }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    HStack(spacing: 12) {
                        Button { workspace.clone() } label: { Label("Клонировать…", systemImage: "arrow.down.to.line") }
                        Button { workspace.initialize() } label: { Label("Создать…", systemImage: "plus") }
                        Menu {
                            Button("Клонировать с GitHub…") { workspace.cloneGitHub() }
                        } label: { Image(systemName: "ellipsis") }
                        .fixedSize()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.top, 28)
                Spacer()
                if let busy = workspace.busy {
                    HStack { ProgressView().controlSize(.small); Text(InterfaceLanguage.translate(busy, locale: locale)); Button("Отменить") { workspace.cancel() } }
                        .padding(.bottom, 18)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 52)
            .background(.background)
            Divider()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Репозитории").font(.title2.bold())
                    Spacer()
                    Button { workspace.showsGroups = true } label: { Image(systemName: "folder.badge.gearshape") }
                        .help("Управлять категориями")
                        .accessibilityLabel("Управлять категориями")
                }
                if workspace.recent.isEmpty, workspace.repositoryGroups.isEmpty {
                    ContentUnavailableView("Нет недавних репозиториев", systemImage: "clock",
                                           description: Text("Здесь появятся папки, которые вы открывали."))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(workspace.repositoryGroups) { group in
                                if !group.paths.isEmpty {
                                    Text(group.title).font(.headline).padding(.top, 7)
                                    ForEach(group.paths, id: \.self) { repositoryButton($0) }
                                }
                            }
                            if !workspace.recent.isEmpty {
                                Text("Недавние").font(.headline).padding(.top, 7)
                                ForEach(workspace.recent, id: \.self) { path in
                                    repositoryButton(path)
                                        .contextMenu { Button("Убрать из недавних") { workspace.forget(path) } }
                                }
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(30)
            .frame(width: 370)
            .background(.bar)
        }
        .overlay {
            if dropTarget {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 3).padding(8)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, url.isFileURL, workspace.busy == nil else { return false }
            workspace.open(url)
            return true
        } isTargeted: { dropTarget = $0 }
    }

    private func repositoryButton(_ path: String) -> some View {
        Button {
            workspace.open(URL(filePath: path))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill").foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text(URL(filePath: path).lastPathComponent).fontWeight(.semibold)
                    Text(path).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(.quaternary.opacity(0.33), in: RoundedRectangle(cornerRadius: 8))
    }

}

#if DEBUG
#Preview("Русский") {
    WelcomeView(workspace: PreviewFixtures.workspace(open: false))
        .environment(\.locale, InterfaceLanguage.russian.locale)
        .frame(width: 1020, height: 650)
}

#Preview("English") {
    WelcomeView(workspace: PreviewFixtures.workspace(open: false))
        .environment(\.locale, InterfaceLanguage.english.locale)
        .frame(width: 1020, height: 650)
}
#endif
