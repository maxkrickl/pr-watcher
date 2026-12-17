import Foundation

struct GraphQLRequest: Encodable {
    let query: String
    let variables: [String: String]
}

struct GraphQLResponse<Payload: Decodable>: Decodable {
    struct Error: Decodable {
        let message: String
    }

    let data: Payload?
    let errors: [Error]?

    var errorMessage: String? {
        errors.map { $0.map(\.message).joined(separator: "; ") }
    }
}

/// Mirrors the shape of `GitHubClient.query`'s response.
struct InvolvedPullRequests: Decodable {
    let viewer: Viewer
    let authored: Search
    let reviewed: Search
    let requested: Search
    let assigned: Search
}

/// Mirrors the shape of `GitHubClient.markReadyForReviewMutation`'s response.
struct MarkReadyForReview: Decodable {
    struct Result: Decodable {}

    // Null when the mutation failed, e.g. because the token lacks write access.
    let markPullRequestReadyForReview: Result?
}

struct Viewer: Decodable {
    let login: String
}

struct Search: Decodable {
    // Nodes are null for results in organisations the token is not SSO-authorised for.
    let nodes: [PullRequestNode?]
}

struct PullRequestNode: Decodable {
    struct Repository: Decodable {
        let nameWithOwner: String
    }

    struct Actor: Decodable {
        let login: String
        let avatarUrl: URL?
    }

    struct Reviews: Decodable {
        let nodes: [ReviewNode?]
    }

    struct ReviewNode: Decodable {
        let id: String
        let state: ReviewState
        let submittedAt: Date?
        let author: Actor?
    }

    struct Commits: Decodable {
        let nodes: [CommitNode?]
    }

    struct CommitNode: Decodable {
        let commit: Commit
    }

    struct Commit: Decodable {
        // Null when no CI ran on the commit.
        let statusCheckRollup: StatusCheckRollup?
    }

    struct StatusCheckRollup: Decodable {
        struct Contexts: Decodable {
            let checkRunCountsByState: [StateCount]?
            let statusContextCountsByState: [StateCount]?
        }

        struct StateCount: Decodable {
            let state: String
            let count: Int
        }

        let state: String
        let contexts: Contexts
    }

    let id: String
    let number: Int
    let title: String
    let url: URL
    let isDraft: Bool
    let updatedAt: Date
    let headRefOid: String
    let reviewDecision: ReviewDecision?
    let changedFiles: Int
    let additions: Int
    let deletions: Int
    let repository: Repository
    // Null when the author's account was deleted.
    let author: Actor?
    let reviews: Reviews
    let commits: Commits
}
