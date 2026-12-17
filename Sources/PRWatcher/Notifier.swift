import Foundation
import PRWatcherCore
import UserNotifications

@MainActor
final class Notifier {
    nonisolated static let urlKey = "url"
    nonisolated static let pullRequestIDKey = "pullRequestID"

    // UNUserNotificationCenter crashes in a process without a bundle identifier, e.g. under `swift run`.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    func requestAuthorization() {
        center?.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func notify(pullRequest: PullRequest, changes: [Change]) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = changes.map(\.message).joined(separator: ", ")
        content.subtitle = "\(pullRequest.repository) #\(pullRequest.number)"
        content.body = pullRequest.title
        content.sound = .default
        content.threadIdentifier = pullRequest.id
        content.userInfo = [Self.urlKey: pullRequest.url.absoluteString, Self.pullRequestIDKey: pullRequest.id]

        let identifier = "\(pullRequest.id):\(changes.map(\.id).joined(separator: ","))"
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    func removeDelivered(pullRequestID: String) {
        guard let center else { return }
        Task {
            let ids = await center.deliveredNotifications()
                .filter { $0.request.content.threadIdentifier == pullRequestID }
                .map(\.request.identifier)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    func removeAllDelivered() {
        center?.removeAllDeliveredNotifications()
    }
}
