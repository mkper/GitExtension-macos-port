import Foundation
import GitCore
import Testing

final class GitHubStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let supplied = request.value(forHTTPHeaderField: "Authorization"),
              supplied == "Bearer fixture", url.host == "api.github.com" else {
            client?.urlProtocol(self, didFailWithError: URLError(.userAuthenticationRequired))
            return
        }
        let path = url.path
        let json: String
        let code: Int
        if path == "/repos/owner/sample/pulls", request.httpMethod == "POST" {
            code = 201
            json = Self.pull
        } else if path == "/repos/owner/sample/pulls" {
            code = 200
            json = "[" + Self.pull + "]"
        } else {
            code = 404
            json = #"{"message":"Fixture not found"}"#
        }
        guard let response = HTTPURLResponse(url: url, statusCode: code,
                                             httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static let pull = """
    {"id":42,"number":15,"title":"Fixture title","state":"open","draft":true,"body":"Fixture body",
    "user":{"login":"fixture"},"head":{"label":"owner:feature"},"base":{"label":"owner:main"},
    "html_url":"https://github.com/owner/sample/pull/15"}
    """
}
