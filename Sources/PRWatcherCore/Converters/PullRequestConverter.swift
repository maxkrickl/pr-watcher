import Foundation

extension PullRequest {
    static func fromGraphQL(_ node: PullRequestNode, role: Role, reviewRequested: Bool) -> PullRequest {
        PullRequest(
            id: node.id,
            number: node.number,
            title: node.title,
            url: node.url,
            repository: node.repository.nameWithOwner,
            author: node.author?.login ?? "ghost",
            authorAvatarURL: node.author?.avatarUrl,
            isDraft: node.isDraft,
            updatedAt: node.updatedAt,
            headSHA: node.headRefOid,
            reviewDecision: node.reviewDecision,
            reviews: node.reviews.nodes.compactMap { $0.map(Review.fromGraphQL) },
            role: role,
            reviewRequested: reviewRequested,
            changedFiles: node.changedFiles,
            additions: node.additions,
            deletions: node.deletions,
            checks: node.commits.nodes.first??.commit.statusCheckRollup.map(Checks.fromGraphQL)
        )
    }
}

extension Checks {
    // Check runs and commit statuses use separate state enums; both are folded into the same four buckets.
    static func fromGraphQL(_ rollup: PullRequestNode.StatusCheckRollup) -> Checks {
        let counts = (rollup.contexts.checkRunCountsByState ?? []) + (rollup.contexts.statusContextCountsByState ?? [])
        func total(_ states: Set<String>) -> Int {
            counts.filter { states.contains($0.state) }.reduce(0) { $0 + $1.count }
        }
        let state: State = switch rollup.state {
        case "SUCCESS": .passed
        case "FAILURE", "ERROR": .failed
        default: .pending
        }
        return Checks(
            state: state,
            passed: total(["SUCCESS"]),
            failed: total(["FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "STARTUP_FAILURE", "ACTION_REQUIRED"]),
            pending: total(["PENDING", "EXPECTED", "QUEUED", "IN_PROGRESS", "WAITING", "REQUESTED"]),
            skipped: total(["SKIPPED", "NEUTRAL", "STALE"])
        )
    }
}

extension Review {
    static func fromGraphQL(_ node: PullRequestNode.ReviewNode) -> Review {
        Review(id: node.id, author: node.author?.login ?? "ghost", state: node.state, submittedAt: node.submittedAt)
    }
}
