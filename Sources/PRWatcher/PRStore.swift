import AppKit
import Observation
import PRWatcherCore
import ServiceManagement

@MainActor
@Observable
final class PRStore {
    private(set) var pullRequests: [PullRequest] = []
    private(set) var state: WatchState
    private(set) var lastError: String?
    private(set) var isRefreshing = false
    private(set) var hasToken = false
    private(set) var teamsWebhook: TeamsWebhook?
    /// In the user defaults rather than the Keychain, because it is no secret.
    private(set) var jiraSite: JiraSite?
    /// Read from the system rather than stored, because the user can also change it in System Settings.
    private(set) var loginItemStatus = SMAppService.mainApp.status

    var pollInterval: TimeInterval {
        didSet {
            UserDefaults.standard.set(pollInterval, forKey: Self.pollIntervalKey)
            startPolling()
        }
    }

    var reviewScope: ReviewScope {
        didSet {
            UserDefaults.standard.set(reviewScope.rawValue, forKey: Self.reviewScopeKey)
            Task { await refresh() }
        }
    }

    private(set) var token: String?
    private var pollTask: Task<Void, Never>?
    private let persistence = StatePersistence()
    private let notifier = Notifier()

    private static let pollIntervalKey = "pollInterval"
    private static let reviewScopeKey = "reviewScope"
    private static let jiraURLKey = "jiraURL"

    init() {
        state = persistence.load()
        let stored = UserDefaults.standard.double(forKey: Self.pollIntervalKey)
        pollInterval = stored > 0 ? stored : 120
        reviewScope = UserDefaults.standard.string(forKey: Self.reviewScopeKey).flatMap(ReviewScope.init) ?? .all
        jiraSite = UserDefaults.standard.string(forKey: Self.jiraURLKey).flatMap { try? JiraSite(urlString: $0) }
    }

    var authored: [PullRequest] { pullRequests.filter { $0.role == .author } }
    var reviewing: [PullRequest] { pullRequests.filter { $0.role == .reviewer } }
    var viewer: String? { state.viewer }

    /// Number of PRs with unseen changes, shown next to the menu bar icon.
    var unseenCount: Int { state.unseen.values.filter { !$0.isEmpty }.count }

    func changes(for pullRequest: PullRequest) -> [Change] {
        state.unseen[pullRequest.id] ?? []
    }

    func start() {
        notifier.requestAuthorization()
        token = Keychain.load(.githubToken)
        hasToken = token != nil
        teamsWebhook = Keychain.load(.teamsWebhookURL).flatMap { try? TeamsWebhook(urlString: $0) }
        startPolling()
    }

    func useToken(_ newToken: String) throws {
        try Keychain.save(newToken, for: .githubToken)
        token = newToken
        hasToken = true
        lastError = nil
        startPolling()
    }

    func importTokenFromGitHubCLI() throws {
        try useToken(GitHubCLI.token())
    }

    func signOut() throws {
        try Keychain.delete(.githubToken)
        pollTask?.cancel()
        token = nil
        hasToken = false
        pullRequests = []
        state = WatchState()
        save()
    }

    func useTeamsWebhook(_ urlString: String) throws {
        let webhook = try TeamsWebhook(urlString: urlString)
        try Keychain.save(webhook.url.absoluteString, for: .teamsWebhookURL)
        teamsWebhook = webhook
    }

    func removeTeamsWebhook() throws {
        try Keychain.delete(.teamsWebhookURL)
        teamsWebhook = nil
    }

    func useJiraSite(_ urlString: String) throws {
        let site = try JiraSite(urlString: urlString)
        UserDefaults.standard.set(site.url.absoluteString, forKey: Self.jiraURLKey)
        jiraSite = site
    }

    func removeJiraSite() {
        UserDefaults.standard.removeObject(forKey: Self.jiraURLKey)
        jiraSite = nil
    }

    func postToTeams(_ pullRequest: PullRequest) async throws {
        guard let teamsWebhook, let token else { return }
        // Opened before posting, so a failure leaves nothing announced in the channel that is still a draft.
        if pullRequest.isDraft {
            try await GitHubClient(token: token).markReadyForReview(pullRequestID: pullRequest.id)
            // Removes the Draft badge without waiting for the next poll, also if posting fails below.
            Task { await refresh() }
        }
        try await teamsWebhook.post(pullRequest, jira: jiraSite)
    }

    func setStartOnLogin(_ enabled: Bool) throws {
        defer { refreshLoginItemStatus() }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    func refreshLoginItemStatus() {
        loginItemStatus = SMAppService.mainApp.status
    }

    func refresh() async {
        guard let token, !isRefreshing else { return }
        isRefreshing = true
        let scope = reviewScope
        await fetch(token: token, scope: scope)
        isRefreshing = false
        // A refresh requested by a scope change while this fetch ran was skipped by the guard; catch up right away.
        if scope != reviewScope { await refresh() }
    }

    private func fetch(token: String, scope: ReviewScope) async {
        do {
            let (viewer, fetched) = try await GitHubClient(token: token).fetchInvolvedPullRequests(scope: scope)
            let fresh = ChangeDetector.apply(fetched: fetched, viewer: viewer, scope: scope, to: &state)
            pullRequests = fetched
            lastError = nil
            save()
            for (pullRequest, changes) in fresh {
                notifier.notify(pullRequest: pullRequest, changes: changes)
            }
        } catch is CancellationError {
            return
        } catch {
            lastError = error.localizedDescription
        }
    }

    func open(_ pullRequest: PullRequest) {
        NSWorkspace.shared.open(pullRequest.url)
        markSeen(pullRequestID: pullRequest.id)
    }

    func markSeen(pullRequestID: String) {
        state.unseen[pullRequestID] = nil
        notifier.removeDelivered(pullRequestID: pullRequestID)
        save()
    }

    func markUnread(pullRequestID: String) {
        guard state.unseen[pullRequestID, default: []].isEmpty else { return }
        state.unseen[pullRequestID] = [
            Change(id: "unread:\(pullRequestID)", kind: .markedUnread, message: "Marked as unread", detectedAt: Date())
        ]
        save()
    }

    func markAllSeen() {
        state.unseen = [:]
        notifier.removeAllDelivered()
        save()
    }

    private func startPolling() {
        pollTask?.cancel()
        guard token != nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                guard let interval = self?.pollInterval else { return }
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    private func save() {
        do {
            try persistence.save(state)
        } catch {
            lastError = "Could not save state: \(error.localizedDescription)"
        }
    }
}
