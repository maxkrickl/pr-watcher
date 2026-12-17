import Foundation

/// The plain channel message that announces a pull request in Teams.
///
/// The webhook body is `{"text": "<html>"}`. The Teams workflow posts it with
/// "Post message in a chat or channel" and the message `@{triggerBody()?['text']}`.
public enum TeamsMessage {
    /// PR titles follow the convention "WE-1234: Summary"; titles without a ticket get a message without Jira link.
    public static func jiraTicket(in title: String) -> String? {
        if title.uppercased().contains("NOTICKET") { return nil }
        guard let match = title.firstMatch(of: /^\s*([A-Z][A-Z0-9]+-\d+)/) else { return nil }
        return String(match.1)
    }

    /// The message as HTML, the format Teams channel messages are written in.
    /// Without a Jira site there is no Jira line, as a ticket key alone is no use in a channel.
    public static func html(for pr: PullRequest, jira: JiraSite?) -> String {
        var lines = ["Pull Request: \(link(pr.url))"]
        if let jira, let ticket = jiraTicket(in: pr.title) {
            lines.append("Jira: \(link(jira.ticketURL(ticket), text: ticket))")
        }
        lines.append("Changed files: \(pr.changedFiles)")
        lines.append("Changed lines: +\(pr.additions) / -\(pr.deletions)")

        return "<p><strong>\(escape(pr.title))</strong></p><p>\(lines.joined(separator: "<br>"))</p>"
    }

    /// The webhook request body.
    public static func payload(for pr: PullRequest, jira: JiraSite?) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["text": html(for: pr, jira: jira)])
    }

    private static func link(_ url: URL, text: String? = nil) -> String {
        let href = escape(url.absoluteString)
        return "<a href=\"\(href)\">\(text.map(escape) ?? href)</a>"
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
