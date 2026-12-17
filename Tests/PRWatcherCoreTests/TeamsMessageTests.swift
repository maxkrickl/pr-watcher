import Foundation
import Testing
@testable import PRWatcherCore

struct TeamsMessageTests {

    @Test(arguments: [
        ("WE-1234: Summary", "WE-1234"),
        ("  BUY-5131, BUY-5132: several tickets", "BUY-5131"),
        ("NOTICKET: Summary", nil),
        ("WE-1234: NOTICKET follow-up", nil),
        ("Summary without ticket", nil),
        ("we-1234: lower case", nil),
    ] as [(String, String?)])
    func jiraTicket(title: String, expected: String?) {
        #expect(TeamsMessage.jiraTicket(in: title) == expected)
    }

    @Test func payloadIsPlainHTMLMessage() throws {
        let data = try TeamsMessage.payload(for: pullRequest(), jira: JiraSite(urlString: "https://jira.example.com"))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: String])

        #expect(Array(json.keys) == ["text"])
        #expect(json["text"] == """
            <p><strong>WE-7: Title</strong></p>\
            <p>Pull Request: <a href="https://github.com/o/r/pull/1">https://github.com/o/r/pull/1</a><br>\
            Jira: <a href="https://jira.example.com/browse/WE-7">WE-7</a><br>\
            Changed files: 3<br>\
            Changed lines: +10 / -2</p>
            """)
    }

    @Test(arguments: [
        "https://jira.example.com/",
        " https://jira.example.com/browse ",
        "https://jira.example.com/browse/",
    ])
    func jiraLinkIgnoresTrailingSlashAndBrowsePath(jiraURL: String) throws {
        let html = TeamsMessage.html(for: pullRequest(), jira: try JiraSite(urlString: jiraURL))
        #expect(html.contains("Jira: <a href=\"https://jira.example.com/browse/WE-7\">WE-7</a>"))
    }

    @Test func messageWithoutJiraSiteHasNoJiraLine() {
        #expect(!TeamsMessage.html(for: pullRequest(), jira: nil).contains("Jira"))
    }

    @Test func titleIsEscaped() {
        let html = TeamsMessage.html(for: pullRequest(title: "WE-7: <b>Fix</b> & \"quote\""), jira: nil)
        #expect(html.hasPrefix("<p><strong>WE-7: &lt;b&gt;Fix&lt;/b&gt; &amp; &quot;quote&quot;</strong></p>"))
    }

    private func pullRequest(title: String = "WE-7: Title") -> PullRequest {
        PullRequest(
            id: "PR1", number: 1, title: title, url: URL(string: "https://github.com/o/r/pull/1")!,
            repository: "o/r", author: "me", authorAvatarURL: nil, isDraft: false, updatedAt: Date(),
            headSHA: "sha", reviewDecision: nil, reviews: [], role: .author, reviewRequested: false,
            changedFiles: 3, additions: 10, deletions: 2, checks: nil
        )
    }
}
