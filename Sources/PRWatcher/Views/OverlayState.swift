import Observation

/// View-local state of the overlay.
/// Held outside the views because SwiftUI's `@State` is a macro whose plugin ships only with Xcode,
/// and this project builds with the Command Line Tools alone.
@MainActor
@Observable
final class OverlayState {
    var showingSettings = false
    var collapsedSections: Set<String> = []
    var hoveredPullRequestID: String?
    var tokenInput = ""
    var webhookInput = ""
    var jiraInput = ""
    @ObservationIgnored var pendingTokenApply: Task<Void, Never>?
    @ObservationIgnored var pendingWebhookApply: Task<Void, Never>?
    @ObservationIgnored var pendingJiraApply: Task<Void, Never>?
    var settingsError: String?
    /// The PR whose "Post to Teams?" confirmation is open; at most one at a time.
    var teamsConfirmingID: String?
    var teamsPostStatus: [String: TeamsPostStatus] = [:]
}

enum TeamsPostStatus: Equatable {
    case posting
    case posted
    case failed(String)
}
