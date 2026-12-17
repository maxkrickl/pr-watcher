import Foundation

public enum ChangeDetector {

    /// Changes on one pull request between two polls.
    /// `previous == nil` means the PR was not in the last poll's result.
    public static func changes(previous: Snapshot?, current pr: PullRequest, viewer: String, now: Date) -> [Change] {
        switch pr.role {
        case .author:
            // A PR that just appeared was opened by the viewer; its reviews are already known to them.
            guard let previous else { return [] }
            let reviews = pr.reviews
                .filter { !previous.reviewIDs.contains($0.id) }
                .filter { $0.author != viewer && $0.state != .pending }
                .map { review in
                    Change(
                        id: "review:\(review.id)",
                        kind: .reviewed,
                        message: "\(review.author) \(verb(for: review.state))",
                        detectedAt: now
                    )
                }
            return reviews + checkChanges(previous: previous, current: pr, now: now)

        case .reviewer:
            var result: [Change] = []
            let wasRequested = previous?.reviewRequested ?? false
            if pr.reviewRequested && !wasRequested {
                result.append(Change(
                    id: "requested:\(pr.headSHA):\(Int(now.timeIntervalSince1970))",
                    kind: .reviewRequested,
                    message: previous == nil ? "\(pr.author) requested your review" : "\(pr.author) re-requested your review",
                    detectedAt: now
                ))
            }
            if let previous, previous.headSHA != pr.headSHA {
                result.append(Change(
                    id: "commits:\(pr.headSHA)",
                    kind: .newCommits,
                    message: "\(pr.author) pushed new commits",
                    detectedAt: now
                ))
            }
            return result
        }
    }

    /// Updates `state` with a fresh poll result and returns the changes that are new since the last poll,
    /// i.e. the ones that should trigger a notification.
    public static func apply(
        fetched: [PullRequest], viewer: String, scope: ReviewScope = .all, to state: inout WatchState, now: Date = Date()
    ) -> [(pullRequest: PullRequest, changes: [Change])] {
        if state.viewer != viewer {
            state = WatchState(viewer: viewer)
        }
        // Switching scope adds or drops a whole set of PRs and flips their "review requested" flag,
        // which would otherwise be reported as a burst of review requests.
        if (state.scope ?? .all) != scope {
            state.baselined = false
            state.scope = scope
        }

        var fresh: [(PullRequest, [Change])] = []
        if state.baselined {
            for pr in fetched {
                let known = Set(state.unseen[pr.id, default: []].map(\.id))
                let detected = changes(previous: state.snapshots[pr.id], current: pr, viewer: viewer, now: now)
                    .filter { !known.contains($0.id) }
                if !detected.isEmpty {
                    // A newer check result supersedes an unseen older one, so a row never shows "failed" next to "passed".
                    if detected.contains(where: { checkKinds.contains($0.kind) }) {
                        state.unseen[pr.id]?.removeAll { checkKinds.contains($0.kind) }
                    }
                    state.unseen[pr.id, default: []].append(contentsOf: detected)
                    fresh.append((pr, detected))
                }
            }
        }

        // PRs that were merged, closed or dropped out of the search are forgotten together with their unseen changes.
        let ids = Set(fetched.map(\.id))
        state.snapshots = Dictionary(uniqueKeysWithValues: fetched.map {
            ($0.id, Snapshot(of: $0, previous: state.snapshots[$0.id]))
        })
        state.unseen = state.unseen.filter { ids.contains($0.key) }
        state.baselined = true
        return fresh
    }

    private static let checkKinds: Set<Change.Kind> = [.checksFailed, .checksPassed]

    private static func checkChanges(previous: Snapshot, current pr: PullRequest, now: Date) -> [Change] {
        guard let checks = pr.checks else { return [] }
        let sameCommit = previous.headSHA == pr.headSHA
        switch checks.state {
        case .failed:
            // On the same commit, an unknown previous result comes from state persisted before checks were tracked;
            // reporting it would flag every already-failing PR once.
            guard !sameCommit || previous.checks == .pending || previous.checks == .passed else { return [] }
            let message = switch checks.failed {
            case 0: "Checks failed"
            case 1: "1 check failed"
            default: "\(checks.failed) checks failed"
            }
            return [Change(id: "checks-failed:\(pr.headSHA)", kind: .checksFailed, message: message, detectedAt: now)]
        case .passed:
            // Routine passes are not worth a notification; a pass after a failure means the fix worked.
            guard previous.lastCheckResult == .failed else { return [] }
            return [Change(id: "checks-passed:\(pr.headSHA)", kind: .checksPassed, message: "All checks passed", detectedAt: now)]
        case .pending:
            return []
        }
    }

    private static func verb(for state: ReviewState) -> String {
        switch state {
        case .approved: "approved"
        case .changesRequested: "requested changes"
        case .dismissed: "had a review dismissed"
        case .commented, .pending, .unknown: "commented"
        }
    }
}
