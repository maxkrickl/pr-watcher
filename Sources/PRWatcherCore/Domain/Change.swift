import Foundation

/// Something that happened on a pull request since the previous poll and the viewer has not looked at yet.
public struct Change: Identifiable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case reviewed
        case newCommits
        case reviewRequested
        case checksFailed
        case checksPassed
        /// Set by the viewer to keep a PR highlighted; carries no event of its own.
        case markedUnread
    }

    /// Stable per event, so the same event detected twice is not reported twice.
    public let id: String
    public let kind: Kind
    public let message: String
    public let detectedAt: Date

    public init(id: String, kind: Kind, message: String, detectedAt: Date) {
        self.id = id
        self.kind = kind
        self.message = message
        self.detectedAt = detectedAt
    }
}

/// The parts of a pull request that change detection compares between polls.
public struct Snapshot: Codable, Sendable, Hashable {
    public let headSHA: String
    public let reviewIDs: Set<String>
    public let reviewRequested: Bool
    // Optional so that state persisted before checks were tracked still decodes; nil then means "unknown".
    public let checks: Checks.State?
    /// The latest passed or failed result, kept while later checks are pending, to tell a fix from a routine pass.
    public let lastCheckResult: Checks.State?

    public init(
        headSHA: String, reviewIDs: Set<String>, reviewRequested: Bool,
        checks: Checks.State? = nil, lastCheckResult: Checks.State? = nil
    ) {
        self.headSHA = headSHA
        self.reviewIDs = reviewIDs
        self.reviewRequested = reviewRequested
        self.checks = checks
        self.lastCheckResult = lastCheckResult
    }

    public init(of pullRequest: PullRequest, previous: Snapshot?) {
        let checks = pullRequest.checks?.state
        self.init(
            headSHA: pullRequest.headSHA,
            reviewIDs: Set(pullRequest.reviews.map(\.id)),
            reviewRequested: pullRequest.reviewRequested,
            checks: checks,
            lastCheckResult: checks == .passed || checks == .failed ? checks : previous?.lastCheckResult
        )
    }
}

/// Everything persisted between app launches.
public struct WatchState: Codable, Sendable, Equatable {
    public var viewer: String?
    /// False until the first successful poll, which records a baseline instead of reporting every existing PR as changed.
    public var baselined: Bool
    public var snapshots: [String: Snapshot]
    public var unseen: [String: [Change]]
    /// The scope the snapshots were taken with. Nil in state persisted before the scope was configurable, which used `.all`.
    public var scope: ReviewScope?

    public init(
        viewer: String? = nil, baselined: Bool = false, snapshots: [String: Snapshot] = [:],
        unseen: [String: [Change]] = [:], scope: ReviewScope? = nil
    ) {
        self.viewer = viewer
        self.baselined = baselined
        self.snapshots = snapshots
        self.unseen = unseen
        self.scope = scope
    }
}
