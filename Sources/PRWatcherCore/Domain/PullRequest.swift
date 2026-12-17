import Foundation

public enum Role: String, Codable, Sendable {
    case author
    case reviewer
}

public enum ReviewState: String, Codable, Sendable {
    case approved = "APPROVED"
    case changesRequested = "CHANGES_REQUESTED"
    case commented = "COMMENTED"
    case dismissed = "DISMISSED"
    case pending = "PENDING"
    case unknown

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ReviewState(rawValue: raw) ?? .unknown
    }
}

public enum ReviewDecision: String, Codable, Sendable {
    case approved = "APPROVED"
    case changesRequested = "CHANGES_REQUESTED"
    case reviewRequired = "REVIEW_REQUIRED"
    case unknown

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ReviewDecision(rawValue: raw) ?? .unknown
    }
}

public struct Review: Codable, Sendable, Hashable {
    public let id: String
    public let author: String
    public let state: ReviewState
    public let submittedAt: Date?

    public init(id: String, author: String, state: ReviewState, submittedAt: Date?) {
        self.id = id
        self.author = author
        self.state = state
        self.submittedAt = submittedAt
    }
}

public struct PullRequest: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let number: Int
    public let title: String
    public let url: URL
    public let repository: String
    public let author: String
    public let authorAvatarURL: URL?
    public let isDraft: Bool
    public let updatedAt: Date
    public let headSHA: String
    public let reviewDecision: ReviewDecision?
    public let reviews: [Review]
    public let role: Role
    /// The viewer's review is currently requested (directly or via a team).
    public let reviewRequested: Bool
    public let changedFiles: Int
    public let additions: Int
    public let deletions: Int
    /// Nil when no CI ran on the head commit.
    public let checks: Checks?

    public init(
        id: String, number: Int, title: String, url: URL, repository: String,
        author: String, authorAvatarURL: URL?, isDraft: Bool, updatedAt: Date,
        headSHA: String, reviewDecision: ReviewDecision?, reviews: [Review],
        role: Role, reviewRequested: Bool, changedFiles: Int, additions: Int, deletions: Int,
        checks: Checks?
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.url = url
        self.repository = repository
        self.author = author
        self.authorAvatarURL = authorAvatarURL
        self.isDraft = isDraft
        self.updatedAt = updatedAt
        self.headSHA = headSHA
        self.reviewDecision = reviewDecision
        self.reviews = reviews
        self.role = role
        self.reviewRequested = reviewRequested
        self.changedFiles = changedFiles
        self.additions = additions
        self.deletions = deletions
        self.checks = checks
    }
}
