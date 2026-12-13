import Foundation

public struct RemoteCommitChecks: CommitCheckProvider {
    let project: CommitCheckProject
    let token: String?
    private let session: URLSession

    public init(project: CommitCheckProject, token: String? = nil, session: URLSession? = nil) {
        self.project = project
        self.token = token
        self.session = session ?? Self.defaultSession
    }

    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        return URLSession(configuration: configuration, delegate: NoCheckRedirects(), delegateQueue: nil)
    }()

    public func checks(for revision: String) async throws -> [CommitCheck] {
        guard [40, 64].contains(revision.count), revision.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { throw GitError(localized: "Укажите полный хеш коммита.") }

        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = project.host
        switch project {
        case .github(let repository):
            let (statuses, checks) = try await GitHub(token: token, session: session).builds(repository, oid: revision)
            return checks.map { CommitCheck(name: $0.name, state: $0.conclusion ?? $0.status, url: $0.detailsUrl) }
                + statuses.map { CommitCheck(name: $0.description ?? $0.context, state: $0.state, url: $0.targetUrl) }
        case .gitlab(let path):
            endpoint.percentEncodedPath = "/api/v4/projects/\(Self.segment(path))/repository/commits/\(revision)/statuses"
            endpoint.queryItems = [.init(name: "per_page", value: "100")]
            let rows: [GitLabCommitStatus] = try await request(endpoint, tokenHeader: "PRIVATE-TOKEN", value: token)
            return rows.map { CommitCheck(name: $0.name, state: $0.status, url: $0.targetUrl) }
        case .azure(let organization, let project, let repository):
            endpoint.percentEncodedPath = "/\(Self.segment(organization))/\(Self.segment(project))/_apis/git/repositories/\(Self.segment(repository))/commits/\(revision)/statuses"
            endpoint.queryItems = [.init(name: "api-version", value: "7.1"), .init(name: "latestOnly", value: "true")]
            let authorization = token.map { "Basic " + Data((":" + $0).utf8).base64EncodedString() }
            let rows: AzureCommitStatuses = try await request(endpoint, tokenHeader: "Authorization", value: authorization)
            return rows.value.map { CommitCheck(name: $0.description ?? $0.context.name, state: $0.state, url: $0.targetUrl) }
        }
    }

    private static func segment(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~")) ?? ""
    }

    private func request<Response: Decodable>(_ endpoint: URLComponents, tokenHeader: String, value: String?) async throws -> Response {
        guard let url = endpoint.url else { throw GitError(localized: "Не удалось сформировать адрес проверок коммита.") }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(value, forHTTPHeaderField: tokenHeader)
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw GitError(localized: "Некорректный ответ сервера.") }
        guard 200..<300 ~= response.statusCode else { throw GitError("\(project.host) · HTTP \(response.statusCode)") }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Response.self, from: data)
    }
}
