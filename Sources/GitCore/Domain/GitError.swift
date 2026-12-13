import Foundation

public struct GitError: LocalizedError, Sendable {
    public let message: String
    private let resource: String.LocalizationValue?
    private let line: Int?

    public var errorDescription: String? { message }

    public init(_ message: String) {
        self.message = message
        resource = nil
        line = nil
    }

    public init(localized resource: String.LocalizationValue, line: Int? = nil) {
        let detail = String(localized: resource)
        self.message = line.map { String(localized: "Строка \($0) · \(detail)") } ?? detail
        self.resource = resource
        self.line = line
    }

    public func localized(in bundle: Bundle, locale: Locale) -> String {
        guard let resource else { return message }
        let detail = String(localized: resource, bundle: bundle, locale: locale)
        guard let line else { return detail }
        return String(localized: "Строка \(line) · \(detail)", bundle: bundle, locale: locale)
    }
}
