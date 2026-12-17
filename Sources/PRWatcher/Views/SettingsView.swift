import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var store: PRStore
    @Bindable var ui: OverlayState

    private let intervals: [(label: String, seconds: TimeInterval)] = [
        ("1 minute", 60), ("2 minutes", 120), ("5 minutes", 300), ("10 minutes", 600), ("15 minutes", 900),
    ]

    var body: some View {
        ScrollView {
            form
        }
        .onAppear {
            store.refreshLoginItemStatus()
            ui.tokenInput = store.token ?? ""
            ui.webhookInput = store.teamsWebhook?.url.absoluteString ?? ""
            ui.jiraInput = store.jiraSite?.url.absoluteString ?? ""
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GitHub login").font(.subheadline.weight(.semibold))
            if store.hasToken {
                HStack {
                    Text(store.viewer.map { "Signed in as @\($0)" } ?? "Token stored")
                    Spacer()
                    Button("Sign out") {
                        run { try store.signOut() }
                        ui.tokenInput = ""
                    }
                }
            }

            Button("Use gh CLI login") {
                run { try store.importTokenFromGitHubCLI() }
                ui.tokenInput = store.token ?? ""
            }
            .help("Copies the token of `gh auth token` into the Keychain")

            SecureField("Personal access token", text: $ui.tokenInput)
                .onSubmit { applyToken(after: .zero) }
                .onChange(of: ui.tokenInput) { applyToken() }
            Text("Classic token with the `repo` scope, or a fine-grained token with access to pull requests: read, or read and write to mark drafts ready when posting to Teams. Authorise it for SSO if your organisation requires that.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Picker("Check every", selection: $store.pollInterval) {
                ForEach(intervals, id: \.seconds) { Text($0.label).tag($0.seconds) }
            }

            Toggle("Hide team review requests", isOn: Binding(
                get: { store.reviewScope == .direct },
                set: { store.reviewScope = $0 ? .direct : .all }
            ))
            Text("\"Reviewing\" then only lists PRs where your review was requested by name, that are assigned to you, or that you have already reviewed.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Start on login", isOn: Binding(
                get: { store.loginItemStatus == .enabled || store.loginItemStatus == .requiresApproval },
                set: { enabled in run { try store.setStartOnLogin(enabled) } }
            ))
            if store.loginItemStatus == .requiresApproval {
                HStack {
                    Text("Allow PR Watcher in System Settings › General › Login Items.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open") { SMAppService.openSystemSettingsLoginItems() }
                        .font(.caption)
                }
            }

            Divider()

            Text("Teams").font(.subheadline.weight(.semibold))
            if store.teamsWebhook != nil {
                HStack {
                    Text("Webhook configured")
                    Spacer()
                    Button("Remove") {
                        run { try store.removeTeamsWebhook() }
                        ui.webhookInput = ""
                    }
                }
            }
            SecureField("Workflows webhook URL", text: $ui.webhookInput)
                .onSubmit { applyWebhook(after: .zero) }
                .onChange(of: ui.webhookInput) { applyWebhook() }
            Text("Lets you post your own PRs as a message to a Teams channel. Needs a Teams workflow that posts the request's text as a message, see the README. Anyone with the URL can post to the channel.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("Jira URL, e.g. https://jira.example.com", text: $ui.jiraInput)
                .onSubmit { applyJira(after: .zero) }
                .onChange(of: ui.jiraInput) { applyJira() }
            Text("A ticket key at the start of a PR title (\"WE-123: …\") becomes a link to <Jira URL>/browse/WE-123 in the message. Leave empty for no link.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let error = ui.settingsError {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
    }

    // Applied after a typing pause rather than per keystroke, so a half-typed or half-pasted value is never used.
    // An emptied field is ignored; "Sign out" and "Remove" are the explicit ways to drop a value.
    private func applyToken(after delay: Duration = .milliseconds(800)) {
        ui.pendingTokenApply?.cancel()
        ui.pendingTokenApply = Task {
            guard (try? await Task.sleep(for: delay)) != nil else { return }
            let token = ui.tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty, token != store.token else { return }
            run { try store.useToken(token) }
        }
    }

    private func applyWebhook(after delay: Duration = .milliseconds(800)) {
        ui.pendingWebhookApply?.cancel()
        ui.pendingWebhookApply = Task {
            guard (try? await Task.sleep(for: delay)) != nil else { return }
            let url = ui.webhookInput.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !url.isEmpty, url != store.teamsWebhook?.url.absoluteString else { return }
            run { try store.useTeamsWebhook(url) }
        }
    }

    // Unlike token and webhook, emptying this field removes the value: it is no secret, so it is quickly typed again.
    private func applyJira(after delay: Duration = .milliseconds(800)) {
        ui.pendingJiraApply?.cancel()
        ui.pendingJiraApply = Task {
            guard (try? await Task.sleep(for: delay)) != nil else { return }
            let url = ui.jiraInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if url.isEmpty {
                store.removeJiraSite()
                ui.settingsError = nil
            } else if url != store.jiraSite?.url.absoluteString {
                run { try store.useJiraSite(url) }
            }
        }
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
            ui.settingsError = nil
        } catch {
            ui.settingsError = error.localizedDescription
        }
    }
}
