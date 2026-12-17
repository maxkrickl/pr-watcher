import Foundation

public enum TeamsWebhookError: LocalizedError, Equatable {
    case invalidURL
    case rejected(status: Int, body: String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "The Teams webhook URL must be an https URL."
        case .rejected(let status, let body): "Teams rejected the message: \(status) - \(body)"
        }
    }
}

/// A Teams Workflows webhook ("Post to a channel when a webhook request is received").
/// Messages are posted as whoever the workflow's "Post message" action is set to: the flow bot or its owner.
public struct TeamsWebhook: Sendable {
    public let url: URL

    public init(urlString: String) throws {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host != nil
        else { throw TeamsWebhookError.invalidURL }
        self.url = url
    }

    public func post(_ pullRequest: PullRequest, jira: JiraSite?, session: URLSession = .shared) async throws {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try TeamsMessage.payload(for: pullRequest, jira: jira)

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw TeamsWebhookError.rejected(status: status, body: String(decoding: data, as: UTF8.self))
        }
    }
}
