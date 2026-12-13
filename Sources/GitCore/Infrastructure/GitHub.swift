import Foundation

public struct GitHub: Sendable {
    private let token: String?
    private let session: URLSession

    public init(token: String? = nil, session: URLSession? = nil) {
        self.token = token
        self.session = session ?? Self.defaultSession
    }

    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 45
        return URLSession(configuration: configuration, delegate: APIOnly(), delegateQueue: nil)
    }()

    public func project(_ repo: GitHubRepository) async throws -> GitHubProject {
        try await request(repo: repo, suffix: "")
    }

    public func pulls(_ repo: GitHubRepository, state: String, page: Int) async throws -> [GitHubPullRequest] {
        try await request(repo: repo, suffix: "/pulls", query: [
            .init(name: "state", value: state), .init(name: "page", value: String(page)),
            .init(name: "per_page", value: "30")
        ])
    }

    public func createPull(_ repo: GitHubRepository, title: String, body: String, base: String,
                           head: String, draft: Bool) async throws -> GitHubPullRequest {
        let payload = Payload(title: title, body: body, base: base, head: head, draft: draft)
        return try await request(repo: repo, suffix: "/pulls", body: JSONEncoder().encode(payload))
    }

    public func fork(_ repo: GitHubRepository) async throws -> GitHubProject {
        try await request(repo: repo, suffix: "/forks", body: Data("{}".utf8))
    }

    public func builds(_ repo: GitHubRepository, oid: String) async throws -> ([GitHubStatus], [GitHubCheck]) {
        guard [40, 64].contains(oid.count), oid.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { throw GitError(localized: "Укажите полный хеш коммита.") }
        async let statuses: CombinedStatus = request(repo: repo, suffix: "/commits/" + oid + "/status")
        async let checks: Checks = request(repo: repo, suffix: "/commits/" + oid + "/check-runs")
        return try await (statuses.statuses, checks.checkRuns)
    }

    private func request<Response: Decodable>(repo: GitHubRepository, suffix: String,
                                               query: [URLQueryItem] = [], body: Data? = nil) async throws -> Response {
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.github.com"
        endpoint.path = "/repos/" + repo.slug + suffix
        endpoint.queryItems = query.isEmpty ? nil : query
        guard let url = endpoint.url else { throw GitError(localized: "Не удалось сформировать адрес GitHub.") }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2026-03-10", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitClient-macOS", forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }

        if let body {
            guard token?.isEmpty == false else { throw GitError(localized: "Добавьте токен GitHub для этой операции.") }
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GitError(localized: "Некорректный ответ GitHub.") }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard 200..<300 ~= http.statusCode else {
            let message = (try? decoder.decode(Failure.self, from: data).message) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitError("GitHub \(http.statusCode) · \(message)")
        }
        return try decoder.decode(Response.self, from: data)
    }
}
