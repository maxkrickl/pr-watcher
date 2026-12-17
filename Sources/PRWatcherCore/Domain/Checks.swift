import Foundation

/// Combined CI result of a pull request's head commit, covering GitHub Actions check runs and commit statuses.
public struct Checks: Codable, Sendable, Hashable {
    public enum State: String, Codable, Sendable {
        case passed
        case failed
        case pending
    }

    public let state: State
    public let passed: Int
    public let failed: Int
    public let pending: Int
    /// Skipped and neutral checks; they neither pass nor fail a PR.
    public let skipped: Int

    public init(state: State, passed: Int, failed: Int, pending: Int, skipped: Int) {
        self.state = state
        self.passed = passed
        self.failed = failed
        self.pending = pending
        self.skipped = skipped
    }
}
