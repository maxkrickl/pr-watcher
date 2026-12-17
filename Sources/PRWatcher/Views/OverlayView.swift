import PRWatcherCore
import SwiftUI

struct OverlayView: View {
    let store: PRStore
    let ui: OverlayState

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            // Both views share one fixed height: the MenuBarExtra window does not shrink reliably when its content does.
            Group {
                if showingSettings {
                    SettingsView(store: store, ui: ui)
                } else {
                    pullRequestList
                }
            }
            .frame(height: 480, alignment: .top)
            Divider()
            footer
        }
        .frame(width: 440)
    }

    // Without a token there is nothing to list, so settings is shown regardless of the toggle.
    private var showingSettings: Bool { ui.showingSettings || !store.hasToken }

    private var header: some View {
        HStack {
            if showingSettings {
                Text("Settings").font(.headline)
            } else {
                Text("Pull Requests").font(.headline)
                if let viewer = store.viewer {
                    Text("@\(viewer)").foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !showingSettings {
                if store.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .help("Refresh now")
                }
            }
            Button { ui.showingSettings.toggle() } label: {
                Image(systemName: showingSettings ? "list.bullet" : "gearshape")
            }
            .buttonStyle(.borderless)
            .help(showingSettings ? "Back to pull requests" : "Settings")
            .disabled(!store.hasToken)
        }
        .padding(10)
    }

    private var pullRequestList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                section("Authored", store.authored)
                section("Reviewing", store.reviewing)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ pullRequests: [PullRequest]) -> some View {
        let collapsed = ui.collapsedSections.contains(title)
        Section {
            if !collapsed {
                sectionContent(pullRequests)
            }
        } header: {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    if collapsed {
                        ui.collapsedSections.remove(title)
                    } else {
                        ui.collapsedSections.insert(title)
                    }
                }
            } label: {
                HStack {
                    Text("\(title) (\(pullRequests.count))")
                    Spacer()
                    Image(systemName: collapsed ? "chevron.up" : "chevron.down")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .background(.bar)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func sectionContent(_ pullRequests: [PullRequest]) -> some View {
        if pullRequests.isEmpty {
            Text("No open pull requests").foregroundStyle(.secondary).padding(10)
        }
        ForEach(pullRequests) { pullRequest in
            PullRequestRow(
                pullRequest: pullRequest,
                changes: store.changes(for: pullRequest),
                hovering: ui.hoveredPullRequestID == pullRequest.id,
                onHover: { inside in
                    if inside {
                        ui.hoveredPullRequestID = pullRequest.id
                    } else if ui.hoveredPullRequestID == pullRequest.id {
                        ui.hoveredPullRequestID = nil
                    }
                },
                onOpen: { store.open(pullRequest) },
                onMarkRead: { store.markSeen(pullRequestID: pullRequest.id) },
                onMarkUnread: { store.markUnread(pullRequestID: pullRequest.id) },
                teams: teamsControls(for: pullRequest)
            )
            Divider()
        }
    }

    private func teamsControls(for pullRequest: PullRequest) -> PullRequestRow.TeamsControls? {
        guard pullRequest.role == .author, store.teamsWebhook != nil else { return nil }
        return PullRequestRow.TeamsControls(
            confirming: ui.teamsConfirmingID == pullRequest.id,
            status: ui.teamsPostStatus[pullRequest.id],
            onRequest: { ui.teamsConfirmingID = pullRequest.id },
            onCancel: { ui.teamsConfirmingID = nil },
            onConfirm: { postToTeams(pullRequest) }
        )
    }

    private func postToTeams(_ pullRequest: PullRequest) {
        ui.teamsConfirmingID = nil
        ui.teamsPostStatus[pullRequest.id] = .posting
        Task {
            do {
                try await store.postToTeams(pullRequest)
                ui.teamsPostStatus[pullRequest.id] = .posted
            } catch {
                ui.teamsPostStatus[pullRequest.id] = .failed(error.localizedDescription)
            }
        }
    }

    private var footer: some View {
        HStack {
            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .help(error)
            }
            Spacer()
            Button("Mark all read") { store.markAllSeen() }
                .disabled(store.unseenCount == 0)
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .font(.caption)
        .padding(10)
    }
}

struct PullRequestRow: View {
    let pullRequest: PullRequest
    let changes: [Change]
    let hovering: Bool
    let onHover: (Bool) -> Void
    let onOpen: () -> Void
    let onMarkRead: () -> Void
    let onMarkUnread: () -> Void
    /// Nil when posting to Teams is not offered for this row.
    let teams: TeamsControls?

    struct TeamsControls {
        let confirming: Bool
        let status: TeamsPostStatus?
        let onRequest: () -> Void
        let onCancel: () -> Void
        let onConfirm: () -> Void
    }

    private var unread: Bool { !changes.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                openButton
                if let teams { teamsButton(teams) }
                readToggle
            }
            if let teams, teams.confirming || teams.status != nil { teamsStatusLine(teams) }
        }
        .background(background)
        .onHover(perform: onHover)
        .contextMenu {
            if unread {
                Button("Mark as read", action: onMarkRead)
            } else {
                Button("Mark as unread", action: onMarkUnread)
            }
            if let teams {
                Divider()
                Button("Post to Teams…", action: teams.onRequest)
            }
        }
    }

    // Posting goes to a shared channel and can't be undone, so the button only opens a confirmation.
    private func teamsButton(_ teams: TeamsControls) -> some View {
        Button(action: teams.onRequest) {
            Image(systemName: "paperplane")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .opacity(hovering ? 1 : 0)
        .disabled(teams.status == .posting)
        .help("Post to Teams")
    }

    @ViewBuilder
    private func teamsStatusLine(_ teams: TeamsControls) -> some View {
        Group {
            if teams.confirming {
                HStack {
                    Text(teamsConfirmation(teams))
                    Spacer()
                    Button("Cancel", action: teams.onCancel)
                    Button("Post", action: teams.onConfirm)
                }
            } else {
                switch teams.status {
                case .posting:
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini)
                        Text("Posting to Teams…")
                    }
                case .posted:
                    Label("Posted to Teams", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .lineLimit(3)
                        .help(message)
                case nil:
                    EmptyView()
                }
            }
        }
        .font(.caption)
        // Aligns with the title: 10 row padding + 22 avatar + 8 spacing.
        .padding(.leading, 40)
        .padding(.trailing, 10)
        .padding(.bottom, 8)
    }

    private func teamsConfirmation(_ teams: TeamsControls) -> String {
        if pullRequest.isDraft { return "Mark this draft ready for review and post it to Teams?" }
        return teams.status == .posted ? "Already posted. Post to Teams again?" : "Post this PR to the Teams channel?"
    }

    // A sibling of the open button rather than nested inside it, because nested buttons don't reliably receive clicks.
    private var readToggle: some View {
        Button(action: unread ? onMarkRead : onMarkUnread) {
            Image(systemName: unread ? "circle.fill" : "circle")
                .font(.system(size: 9))
                .foregroundStyle(unread ? Color.accentColor : .secondary)
                .frame(width: 20, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .padding(.trailing, 6)
        .opacity(unread || hovering ? 1 : 0)
        .help(unread ? "Mark as read" : "Mark as unread")
    }

    private var openButton: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 8) {
                AsyncImage(url: pullRequest.authorAvatarURL) { image in
                    image.resizable()
                } placeholder: {
                    Image(systemName: "person.crop.circle").resizable().foregroundStyle(.secondary)
                }
                .frame(width: 22, height: 22)
                .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(pullRequest.title)
                        .fontWeight(changes.isEmpty ? .regular : .semibold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        Text("\(pullRequest.repository) #\(pullRequest.number)")
                        if pullRequest.role == .reviewer { Text("by \(pullRequest.author)") }
                        TimelineView(.everyMinute) { context in
                            Text(Self.age(of: pullRequest.updatedAt, now: context.date))
                        }
                        if let checks = pullRequest.checks { checksIndicator(checks) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    badges
                    ForEach(changes.filter { $0.kind != .markedUnread }) { change in
                        Label(change.message, systemImage: Self.icon(for: change.kind))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding([.vertical, .leading], 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(pullRequest.url.absoluteString)
    }

    private func checksIndicator(_ checks: Checks) -> some View {
        HStack(spacing: 2) {
            switch checks.state {
            case .passed: Image(systemName: "checkmark")
            case .failed:
                Image(systemName: "xmark")
                if checks.failed > 0 { Text("\(checks.failed)") }
            case .pending: Image(systemName: "clock")
            }
        }
        .fontWeight(.semibold)
        .foregroundStyle(Self.color(for: checks.state))
        .help(Self.summary(of: checks))
    }

    // The unread highlight takes precedence: it marks what needs attention, the check tint only adds context.
    private var background: Color {
        if !changes.isEmpty { return Color.accentColor.opacity(hovering ? 0.25 : 0.15) }
        if let checks = pullRequest.checks { return Self.color(for: checks.state).opacity(hovering ? 0.14 : 0.07) }
        return hovering ? Color.primary.opacity(0.06) : .clear
    }

    private static func color(for state: Checks.State) -> Color {
        switch state {
        case .passed: .green
        case .failed: .red
        case .pending: .yellow
        }
    }

    private static func summary(of checks: Checks) -> String {
        let parts = [
            (checks.failed, "failed"), (checks.pending, "running"), (checks.passed, "passed"), (checks.skipped, "skipped"),
        ]
        return parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " · ")
    }

    @ViewBuilder
    private var badges: some View {
        HStack(spacing: 4) {
            if pullRequest.isDraft { Badge(text: "Draft", color: .gray) }
            if pullRequest.reviewRequested { Badge(text: "Review requested", color: .orange) }
            switch pullRequest.reviewDecision {
            case .approved: Badge(text: "Approved", color: .green)
            case .changesRequested: Badge(text: "Changes requested", color: .red)
            default: EmptyView()
            }
        }
    }

    private static func age(of date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return "just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: now)
    }

    private static func icon(for kind: Change.Kind) -> String {
        switch kind {
        case .reviewed: "text.bubble"
        case .newCommits: "arrow.up.circle"
        case .reviewRequested: "eye"
        case .checksFailed: "xmark.circle"
        case .checksPassed: "checkmark.circle"
        case .markedUnread: "circle.fill"
        }
    }
}

private struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}
