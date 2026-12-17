import Foundation

public enum GitHubCLIError: LocalizedError {
    case notFound
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notFound: "The gh CLI was not found in /opt/homebrew/bin, /usr/local/bin or /usr/bin."
        case .failed(let output): "gh auth token failed: \(output)"
        }
    }
}

public enum GitHubCLI {
    /// The token the gh CLI is logged in with.
    public static func token() throws -> String {
        // Apps started from Finder get a minimal PATH without Homebrew, so gh is looked up explicitly.
        let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]
        guard let gh = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw GitHubCLIError.notFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: gh)
        process.arguments = ["auth", "token", "--hostname", "github.com"]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()

        let output = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0, !output.isEmpty else {
            let error = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw GitHubCLIError.failed(error.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return output
    }
}
