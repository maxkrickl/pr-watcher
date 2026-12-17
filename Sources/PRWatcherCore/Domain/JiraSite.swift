import Foundation

public enum JiraSiteError: LocalizedError, Equatable {
    case invalidURL

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "The Jira URL must be an http or https URL."
        }
    }
}

/// The Jira instance that ticket keys in PR titles link to.
public struct JiraSite: Sendable, Equatable {
    public let url: URL

    public init(urlString: String) throws {
        guard var url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https" || url.scheme == "http", url.host != nil
        else { throw JiraSiteError.invalidURL }
        // Copying the address of a ticket list from the browser yields ".../browse", which ticketURL adds itself.
        if url.lastPathComponent == "browse" {
            url.deleteLastPathComponent()
        }
        self.url = url
    }

    public func ticketURL(_ key: String) -> URL {
        url.appending(path: "browse/\(key)")
    }
}
