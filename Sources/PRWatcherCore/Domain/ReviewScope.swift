import Foundation

/// Which review requests make a PR the viewer did not author show up under "Reviewing".
/// PRs the viewer has already reviewed or is assigned to are listed in both scopes.
public enum ReviewScope: String, Codable, Sendable {
    /// Requests addressed to the viewer by name or to any team they are in.
    case all
    /// Only requests addressed to the viewer by name.
    case direct
}
