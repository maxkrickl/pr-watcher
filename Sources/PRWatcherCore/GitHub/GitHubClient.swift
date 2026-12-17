import Foundation

public enum GitHubError: LocalizedError, Equatable {
    case unauthorized
    case http(status: Int)
    case graphQL(String)

    public var errorDescription: String? {
        switch self {
        case .unauthorized: "GitHub rejected the token (401). Check that it is valid and SSO-authorised."
        case .http(let status): "GitHub responded with HTTP \(status)."
        case .graphQL(let message): "GitHub: \(message)"
        }
    }
}

public struct GitHubClient: Sendable {
    private let token: String
    private let session: URLSession

    public init(token: String, session: URLSession = .shared) {
        self.token = token
        self.session = session
    }

    /// Open pull requests the viewer authored, reviewed, is requested to review or is assigned to, newest first.
    /// A PR the viewer authored is only listed as `.author`, even if they also commented on it.
    public func fetchInvolvedPullRequests(scope: ReviewScope) async throws -> (viewer: String, pullRequests: [PullRequest]) {
        let response: GraphQLResponse<InvolvedPullRequests> = try await send(Self.query(scope: scope))
        // Errors alongside data are expected (e.g. PRs in organisations without SSO authorisation) and not fatal.
        guard let payload = response.data else {
            throw GitHubError.graphQL(response.errorMessage ?? "empty response")
        }
        return (payload.viewer.login, Self.merge(payload))
    }

    /// Turns a draft into a pull request that is open for review.
    public func markReadyForReview(pullRequestID: String) async throws {
        let response: GraphQLResponse<MarkReadyForReview> = try await send(
            Self.markReadyForReviewMutation, variables: ["id": pullRequestID]
        )
        guard response.data?.markPullRequestReadyForReview != nil else {
            throw GitHubError.graphQL(response.errorMessage ?? "empty response")
        }
    }

    private func send<Payload: Decodable>(
        _ query: String, variables: [String: String] = [:]
    ) async throws -> GraphQLResponse<Payload> {
        var request = URLRequest(url: URL(string: "https://api.github.com/graphql")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(GraphQLRequest(query: query, variables: variables))

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw GitHubError.unauthorized }
        guard (200..<300).contains(status) else { throw GitHubError.http(status: status) }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GraphQLResponse<Payload>.self, from: data)
    }

    static func merge(_ payload: InvolvedPullRequests) -> [PullRequest] {
        let requestedIDs = Set(payload.requested.nodes.compactMap { $0?.id })
        var byID: [String: PullRequest] = [:]

        for node in payload.authored.nodes.compactMap({ $0 }) {
            byID[node.id] = .fromGraphQL(node, role: .author, reviewRequested: false)
        }
        let others = payload.reviewed.nodes + payload.requested.nodes + payload.assigned.nodes
        for node in others.compactMap({ $0 }) where byID[node.id] == nil {
            byID[node.id] = .fromGraphQL(node, role: .reviewer, reviewRequested: requestedIDs.contains(node.id))
        }
        return byID.values.sorted { $0.updatedAt > $1.updatedAt }
    }

    // `reviews(last: 50)` is enough to spot new reviews between polls; older ones only matter for the baseline.
    // `contexts(first: 1)` only because GitHub requires a page size; the counts by state cover all contexts.
    // `user-review-requested` matches only requests addressed to the user by name, `review-requested` also team requests.
    static func query(scope: ReviewScope) -> String {
        let requested = switch scope {
        case .all: "review-requested:@me"
        case .direct: "user-review-requested:@me"
        }
        return """
        query {
          viewer { login }
          authored: search(query: "is:pr is:open archived:false author:@me", type: ISSUE, first: 50) { ...prs }
          reviewed: search(query: "is:pr is:open archived:false reviewed-by:@me", type: ISSUE, first: 50) { ...prs }
          requested: search(query: "is:pr is:open archived:false \(requested)", type: ISSUE, first: 50) { ...prs }
          assigned: search(query: "is:pr is:open archived:false assignee:@me", type: ISSUE, first: 50) { ...prs }
        }
        fragment prs on SearchResultItemConnection {
          nodes {
            ... on PullRequest {
              id number title url isDraft updatedAt headRefOid reviewDecision changedFiles additions deletions
              repository { nameWithOwner }
              author { login avatarUrl }
              reviews(last: 50) { nodes { id state submittedAt author { login avatarUrl } } }
              commits(last: 1) { nodes { commit { statusCheckRollup { state contexts(first: 1) {
                checkRunCountsByState { state count } statusContextCountsByState { state count }
              } } } } }
            }
          }
        }
        """
    }

    static let markReadyForReviewMutation = """
    mutation($id: ID!) {
      markPullRequestReadyForReview(input: { pullRequestId: $id }) { clientMutationId }
    }
    """
}
