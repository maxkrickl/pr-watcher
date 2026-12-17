# PR Watcher

A macOS menu bar app that keeps track of the GitHub pull requests you are involved in, as author or as reviewer, and notifies you when something happens on them.

It runs in the menu bar only, without a Dock icon. Clicking the icon opens a list of your open pull requests; pull requests with news are highlighted until you have looked at them.

---

## For users

### What it does

- Lists your open pull requests in two collapsible groups:
  - **Authored**: pull requests you opened.
  - **Reviewing**: pull requests you have reviewed or whose review is requested from you.
- Checks GitHub periodically (every 1 to 15 minutes) and sends a macOS notification when:
  - someone reviews one of your pull requests (approves, requests changes or comments),
  - CI checks on one of your pull requests fail, or pass again after having failed,
  - your review is requested or re-requested,
  - new commits are pushed to a pull request you review.
- Shows per pull request: title, repository and number, age, author (for reviews), CI status, and badges for *Draft*, *Review requested*, *Approved* and *Changes requested*.
- Posts one of your pull requests as a message to a Microsoft Teams channel, if you set up a webhook.

### Prerequisites

Required:

- **A Mac with Apple silicon** (M1 or later). The app is built for `arm64` only and does not run on Intel Macs.
- **macOS 14 (Sonoma) or later.** It has been tested on macOS 27.
- **A GitHub account** with access to the repositories whose pull requests you want to watch.
- **A way to sign in to GitHub**, one of:
  - a personal access token (see *First start* for the required permissions), or
  - the [GitHub CLI](https://cli.github.com), installed via Homebrew or the official installer and signed in with `gh auth login`. The app looks for `gh` in `/opt/homebrew/bin`, `/usr/local/bin` and `/usr/bin`.

Optional:

- **Posting to Teams:** a Teams channel in which you may create Workflows.
- **Marking drafts ready:** write access to the repository.

Nothing else needs to be installed. Swift and all frameworks the app uses are part of macOS.

### Installation

Copy `PRWatcher.app` to `/Applications` (or `~/Applications`) and open it.

The app is not signed with an Apple Developer ID. If you received it as a download, by mail, chat or AirDrop, macOS blocks the first start. Allow it under **System Settings › Privacy & Security › Open Anyway**, or remove the quarantine flag in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/PRWatcher.app
```

### First start

1. Allow notifications when macOS asks.
2. The settings open automatically. Sign in with one of:
   - **Use gh CLI login**: takes over the token of the [GitHub CLI](https://cli.github.com) (`gh auth login` must have been run before).
   - **Personal access token**: paste a token. Use a classic token with the `repo` scope, or a fine-grained token with access to pull requests. It needs write access only for marking drafts as ready when posting to Teams. If your organisation uses SSO, authorise the token for it.
3. Switch back to the list with the list icon in the top right corner.

The first check only records the current state. Notifications start with changes after that.

### The list

| Element | Meaning |
|---|---|
| Blue row, bold title, dot on the right | Something changed that you have not looked at yet; the changes are listed below the title |
| ✓ green | All CI checks passed |
| ✗ red with a number | That many CI checks failed |
| 🕒 yellow | CI checks are still running |
| Light green, red or yellow row | The CI status of a row without unseen changes |

Hover over the CI icon to see the counts of failed, running, passed and skipped checks.

- **Click a row** to open the pull request in the browser; this marks it as read.
- **Click the dot** on the right, or use the context menu (right click), to mark a pull request as read or unread.
- **Mark all read** in the footer clears all highlights.
- **Click a group header** to collapse or expand it.
- The ↻ button checks GitHub immediately.

The number next to the menu bar icon is the count of pull requests with unseen changes.

### Settings

Open them with the gear icon; the list icon leads back. All changes take effect immediately.

- **GitHub login**: sign in or out, see above.
- **Check every**: how often GitHub is checked.
- **Hide team review requests**: with this on, *Reviewing* lists only pull requests where your review was requested by name, not via a team, plus the ones you have already reviewed.
- **Start on login**: starts the app when you log in to your Mac. If macOS asks for approval, allow it under *System Settings › General › Login Items*.
- **Teams**: the webhook URL for posting to a Teams channel, see below.

### Posting a pull request to Teams

The app posts a plain channel message, not a card. The Teams template for webhooks posts only cards, so its last step has to be swapped once:

1. In Teams, open the channel's menu (**…**) › **Workflows** › *Post to a channel when a webhook request is received*, and finish the wizard.
2. Open the new workflow for editing (Teams › **Workflows** app, or [make.powerautomate.com](https://make.powerautomate.com)).
3. Delete the steps that post cards. Depending on the template version, that is either the *Send each adaptive card* loop, or the condition *Attachments is null* with both branches (*Post card in a chat or channel 1* under *True*, the *For each* loop under *False*). The steps *Initialize variable (Body)* and *(Attachments)* can stay. If a *Post card…* step is left in the flow, the run fails with `Property 'type' must be 'AdaptiveCard'`.
4. After the trigger, add **Microsoft Teams › Post message in a chat or channel**:
   - **Post as**: *User* to post under your own name, or *Flow bot*.
   - **Post in**: *Channel*, then pick the team and channel.
   - **Message**: switch to the expression editor and enter `triggerBody()?['text']`.
5. Save, and copy the URL from the trigger *When a Teams webhook request is received*.
6. Paste the URL in the settings under **Teams**. Anyone who has this URL can post to the channel.
7. In the list, hover over one of your own pull requests and click the paper plane, or choose **Post to Teams…** from the context menu, then confirm.

The webhook body is `{"text": "<html>"}`. The message shows the title, a link to the pull request, the Jira ticket and the number of changed files and lines. The Jira ticket is taken from the beginning of the title (e.g. `WE-407: …`). Titles containing `NOTICKET` get no ticket link.

The webhook accepts the request before the workflow runs, so the app cannot see whether posting worked. If no message appears, check the workflow's run history in Power Automate.

If the pull request is still a draft, it is marked **ready for review** on GitHub before it is posted. If that fails, nothing is posted.

### Where your data is stored

- **GitHub token and Teams webhook URL:** in your macOS Keychain, under the service name `PRWatcher`.
- **Which changes you have seen:** `~/Library/Application Support/PRWatcher/state.json`.
- **Settings:** the user defaults of `de.fashion-digital.prwatcher`.

The app talks only to the GitHub API and, when you post, to your Teams webhook.

---

## For developers

### Requirements

- macOS 14 or later.
- Swift 6 toolchain. The Xcode Command Line Tools are enough (`xcode-select --install`); Xcode is not needed.

### Project layout

```
Package.swift
Sources/
  PRWatcherCore/          UI-free logic, unit tested
    Domain/               Pull request, change, CI checks and review scope types
    Converters/           GitHub GraphQL response → domain types
    GitHub/               GraphQL client and gh CLI token import
    Teams/                Channel message payload and webhook client
    ChangeDetector.swift  Decides what counts as a change between two polls
    Keychain.swift, StatePersistence.swift
  PRWatcher/              SwiftUI menu bar app (MenuBarExtra), store, notifications, views
Tests/PRWatcherCoreTests/ Swift Testing tests for change detection and the Teams message
Resources/                Info.plist and app icon for the bundle
scripts/generate-icon.swift
build-app.sh              Builds build/PRWatcher.app
```

All GitHub data comes from one GraphQL query with three searches (authored by, reviewed by and review requested from the viewer). See `GitHubClient.query(scope:)`.

### Build and run

```sh
swift build
swift run PRWatcher
```

Running without the bundle is fine for working on the UI and the GitHub logic. Notifications are disabled there, because macOS only delivers them for apps with a bundle identifier. Use the bundle for anything that depends on it.

### Tests

```sh
swift test
```

With the Command Line Tools only, the test build sometimes fails with `plugin for module 'TestingMacros' not found`. Running the same command again has so far succeeded; the cause is unknown.

### Bundle

```sh
./build-app.sh
open build/PRWatcher.app
```

The script builds a release binary, puts it into `build/PRWatcher.app` together with `Resources/Info.plist` and the icon, and signs the bundle ad hoc. `Info.plist` sets `LSUIElement`, which hides the Dock icon.

To replace a running instance after a rebuild:

```sh
osascript -e 'quit app id "de.fashion-digital.prwatcher"'
open build/PRWatcher.app
```

Every rebuild changes the ad-hoc signature, so macOS asks again for access to the Keychain items on the first start.

**Distribution limits:**
- The bundle contains only the architecture of the building Mac (`arm64` on Apple silicon).
- It is not notarized, which triggers the Gatekeeper prompt described under *Installation*. Signing with a Developer ID and notarizing it would remove that prompt.
- Alternatively, anyone with the Command Line Tools can build the bundle from source.

### Icons

- **App icon:** drawn by `scripts/generate-icon.swift`, which writes `Resources/AppIcon.icns` and a preview `Resources/AppIcon.png`. Run it from the project root:

  ```sh
  swift scripts/generate-icon.swift
  ```

- **Menu bar icon:** drawn at runtime by `Sources/PRWatcher/Views/MenuBarIcon.swift` as a template image, which macOS tints for light and dark menu bars. It uses the same glyph coordinates as the app icon script; change both together.

### Organisation-specific values

- Bundle identifier `de.fashion-digital.prwatcher` in `Resources/Info.plist`.
- Jira base URL in `Sources/PRWatcherCore/Teams/TeamsMessage.swift`.
