import Foundation
import Testing
@testable import PRWatcherCore

private let viewer = "me"
private let now = Date(timeIntervalSince1970: 1_000_000)

private func pullRequest(
    id: String = "PR1", role: Role, headSHA: String = "sha1", reviews: [Review] = [], reviewRequested: Bool = false,
    checks: Checks.State? = nil
) -> PullRequest {
    PullRequest(
        id: id, number: 1, title: "Title", url: URL(string: "https://github.com/o/r/pull/1")!, repository: "o/r",
        author: role == .author ? viewer : "alice", authorAvatarURL: nil, isDraft: false, updatedAt: now,
        headSHA: headSHA, reviewDecision: nil, reviews: reviews, role: role, reviewRequested: reviewRequested,
        changedFiles: 1, additions: 1, deletions: 0,
        checks: checks.map { Checks(state: $0, passed: 1, failed: $0 == .failed ? 2 : 0, pending: 0, skipped: 0) }
    )
}

private func poll(_ pullRequests: [PullRequest], into state: inout WatchState) -> [Change] {
    ChangeDetector.apply(fetched: pullRequests, viewer: viewer, to: &state, now: now).flatMap(\.changes)
}

private func review(_ id: String, by author: String, _ state: ReviewState = .approved) -> Review {
    Review(id: id, author: author, state: state, submittedAt: now)
}

struct ChangeDetectorTests {

    @Test func firstPollOnlyRecordsBaseline() {
        var state = WatchState()
        let fresh = ChangeDetector.apply(
            fetched: [pullRequest(role: .reviewer, reviewRequested: true)], viewer: viewer, to: &state, now: now
        )
        #expect(fresh.isEmpty)
        #expect(state.baselined)
        #expect(state.snapshots["PR1"] != nil)
    }

    @Test func newReviewByOtherOnAuthoredPullRequestIsReported() {
        var state = WatchState()
        _ = ChangeDetector.apply(fetched: [pullRequest(role: .author)], viewer: viewer, to: &state, now: now)

        let fresh = ChangeDetector.apply(
            fetched: [pullRequest(role: .author, reviews: [review("R1", by: "bob", .changesRequested)])],
            viewer: viewer, to: &state, now: now
        )

        #expect(fresh.map(\.changes).flatMap { $0 }.map(\.message) == ["bob requested changes"])
        #expect(state.unseen["PR1"]?.count == 1)
    }

    @Test func ownAndPendingReviewsAreIgnored() {
        let previous = Snapshot(headSHA: "sha1", reviewIDs: [], reviewRequested: false)
        let current = pullRequest(role: .author, reviews: [review("R1", by: viewer), review("R2", by: "bob", .pending)])
        #expect(ChangeDetector.changes(previous: previous, current: current, viewer: viewer, now: now).isEmpty)
    }

    @Test func newCommitsOnReviewedPullRequestAreReported() {
        let previous = Snapshot(headSHA: "sha1", reviewIDs: [], reviewRequested: false)
        let changes = ChangeDetector.changes(
            previous: previous, current: pullRequest(role: .reviewer, headSHA: "sha2"), viewer: viewer, now: now
        )
        #expect(changes.map(\.kind) == [.newCommits])
    }

    @Test func reRequestedReviewIsReported() {
        let previous = Snapshot(headSHA: "sha1", reviewIDs: [], reviewRequested: false)
        let changes = ChangeDetector.changes(
            previous: previous, current: pullRequest(role: .reviewer, reviewRequested: true), viewer: viewer, now: now
        )
        #expect(changes.map(\.message) == ["alice re-requested your review"])
    }

    @Test func newlyAppearedAuthoredPullRequestIsNotReported() {
        let changes = ChangeDetector.changes(
            previous: nil, current: pullRequest(role: .author, reviews: [review("R1", by: "bob")]), viewer: viewer, now: now
        )
        #expect(changes.isEmpty)
    }

    @Test func unchangedPollReportsNothingTwice() {
        var state = WatchState()
        _ = ChangeDetector.apply(fetched: [pullRequest(role: .reviewer)], viewer: viewer, to: &state, now: now)
        let pushed = [pullRequest(role: .reviewer, headSHA: "sha2")]
        #expect(ChangeDetector.apply(fetched: pushed, viewer: viewer, to: &state, now: now).count == 1)
        #expect(ChangeDetector.apply(fetched: pushed, viewer: viewer, to: &state, now: now).isEmpty)
        #expect(state.unseen["PR1"]?.count == 1)
    }

    @Test func closedPullRequestsAreForgotten() {
        var state = WatchState()
        _ = ChangeDetector.apply(fetched: [pullRequest(role: .reviewer)], viewer: viewer, to: &state, now: now)
        _ = ChangeDetector.apply(fetched: [pullRequest(role: .reviewer, headSHA: "sha2")], viewer: viewer, to: &state, now: now)

        _ = ChangeDetector.apply(fetched: [], viewer: viewer, to: &state, now: now)

        #expect(state.snapshots.isEmpty)
        #expect(state.unseen.isEmpty)
    }

    @Test func switchingAccountResetsBaseline() {
        var state = WatchState()
        _ = ChangeDetector.apply(fetched: [pullRequest(role: .reviewer)], viewer: viewer, to: &state, now: now)
        let fresh = ChangeDetector.apply(
            fetched: [pullRequest(role: .reviewer, headSHA: "sha2")], viewer: "someone-else", to: &state, now: now
        )
        #expect(fresh.isEmpty)
        #expect(state.viewer == "someone-else")
    }

    @Test func switchingScopeRecordsNewBaselineInsteadOfReportingRequests() {
        var state = WatchState()
        _ = ChangeDetector.apply(fetched: [], viewer: viewer, scope: .direct, to: &state, now: now)

        let teamRequested = [pullRequest(role: .reviewer, reviewRequested: true)]
        #expect(ChangeDetector.apply(fetched: teamRequested, viewer: viewer, scope: .all, to: &state, now: now).isEmpty)
        #expect(state.scope == .all)
        #expect(state.snapshots["PR1"] != nil)
    }

    @Test func failingChecksOnAuthoredPullRequestAreReportedOnce() {
        var state = WatchState()
        _ = poll([pullRequest(role: .author, checks: .pending)], into: &state)

        #expect(poll([pullRequest(role: .author, checks: .failed)], into: &state).map(\.message) == ["2 checks failed"])
        #expect(poll([pullRequest(role: .author, checks: .failed)], into: &state).isEmpty)
    }

    @Test func failingChecksOnNewCommitAreReportedWithoutSeeingThemPending() {
        var state = WatchState()
        _ = poll([pullRequest(role: .author, checks: .failed)], into: &state)

        #expect(poll([pullRequest(role: .author, headSHA: "sha2", checks: .failed)], into: &state).map(\.kind) == [.checksFailed])
    }

    @Test func failingChecksWithUnknownPreviousResultAreNotReported() {
        let previous = Snapshot(headSHA: "sha1", reviewIDs: [], reviewRequested: false)
        let changes = ChangeDetector.changes(
            previous: previous, current: pullRequest(role: .author, checks: .failed), viewer: viewer, now: now
        )
        #expect(changes.isEmpty)
    }

    @Test func passingChecksAreReportedOnlyAfterAFailure() {
        var state = WatchState()
        _ = poll([pullRequest(role: .author, checks: .pending)], into: &state)
        #expect(poll([pullRequest(role: .author, checks: .passed)], into: &state).isEmpty)

        _ = poll([pullRequest(role: .author, headSHA: "sha2", checks: .failed)], into: &state)
        _ = poll([pullRequest(role: .author, headSHA: "sha3", checks: .pending)], into: &state)
        #expect(poll([pullRequest(role: .author, headSHA: "sha3", checks: .passed)], into: &state).map(\.kind) == [.checksPassed])
        #expect(state.unseen["PR1"]?.map(\.kind) == [.checksPassed])
    }

    @Test func checksOnReviewedPullRequestsAreNotReported() {
        var state = WatchState()
        _ = poll([pullRequest(role: .reviewer, checks: .pending)], into: &state)
        #expect(poll([pullRequest(role: .reviewer, checks: .failed)], into: &state).isEmpty)
    }
}
