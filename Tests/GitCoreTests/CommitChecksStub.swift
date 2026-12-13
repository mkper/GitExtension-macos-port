import Foundation

final class CommitChecksStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return fail() }
        let json: String
        switch url.host {
        case "gitlab.com":
            guard url.absoluteString.contains("/projects/team%2Fsample/repository/commits/"),
                  request.value(forHTTPHeaderField: "PRIVATE-TOKEN") == "fixture" else { return fail() }
            json = #"[{"name":"unit-test","status":"success","target_url":"https://gitlab.com/test"}]"#
        case "dev.azure.com":
            guard url.absoluteString.contains("/team/My%20Project/_apis/git/repositories/sample/"),
                  url.absoluteString.contains("api-version=7.1"),
                  request.value(forHTTPHeaderField: "Authorization") == "Basic OmZpeHR1cmU=" else { return fail() }
            json = #"{"value":[{"state":"failed","context":{"name":"build"},"targetUrl":"https://dev.azure.com/build"}]}"#
        default: return fail()
        }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else { return fail() }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
    private func fail() { client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)) }
}
