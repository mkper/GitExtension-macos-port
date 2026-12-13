import GitCore
import SwiftUI

struct BuildStatusView: View {
    @Environment(\.locale) private var locale
    private var language: InterfaceLanguage { InterfaceLanguage(locale: locale) }
    let project: CommitCheckProject
    let oid: String
    var loadsRemoteData = true
    @State private var checks: [CommitCheck] = []
    @State private var loading = false
    @State private var error = ""
    @State private var reload = 0
    @State private var showsToken = false
    @State private var token = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(project.host).font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Button("Токен…") {
                    token = ""
                    showsToken = true
                }
                .disabled(!loadsRemoteData)
                Button("Обновить") { reload += 1 }.disabled(!loadsRemoteData || loading)
            }
            .padding(10)
            Divider()
            Group {
                if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if checks.isEmpty {
                    ContentUnavailableView("Нет результатов сборки", systemImage: "checkmark.seal", description: Text(error))
                } else {
                    List {
                        ForEach(Array(checks.enumerated()), id: \.offset) { _, check in
                            HStack {
                                Label(check.name, systemImage: check.symbol)
                                Spacer()
                                Text(language.checkState(check.state)).font(.caption.monospaced()).foregroundStyle(.secondary)
                                if let url = check.url, url.scheme == "https" { Link("Открыть", destination: url) }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
        }
        .alert("Токен проверок", isPresented: $showsToken) {
            SecureField("Токен", text: $token)
            Button("Сохранить") { updateToken(token) }
            Button("Удалить", role: .destructive) { updateToken("") }
            Button("Отмена", role: .cancel) { token = "" }
        } message: {
            Text(project.authenticationAccount)
        }
        .task(id: [String(describing: project), oid, String(reload)]) {
            guard loadsRemoteData else { return }
            loading = true
            defer { if !Task.isCancelled { loading = false } }
            do {
                let stored = try await GitHubToken.read(account: project.authenticationAccount)
                let result = try await RemoteCommitChecks(project: project, token: stored).checks(for: oid)
                guard !Task.isCancelled else { return }
                checks = result
                error = ""
            } catch {
                guard !Task.isCancelled else { return }
                checks = []
                self.error = language.message(error)
            }
        }
    }

    private func updateToken(_ value: String) {
        token = ""
        Task {
            do {
                if value.isEmpty { try await GitHubToken.remove(account: project.authenticationAccount) }
                else { try await GitHubToken.write(value, account: project.authenticationAccount) }
                reload += 1
            } catch {
                checks = []
                self.error = language.message(error)
            }
        }
    }
}

#if DEBUG
#Preview {
    BuildStatusView(project: .github(PreviewFixtures.github), oid: PreviewRepository.commit.id, loadsRemoteData: false)
        .frame(width: 600, height: 320)
}
#endif
