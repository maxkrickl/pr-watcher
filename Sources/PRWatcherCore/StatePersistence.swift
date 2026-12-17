import Foundation

/// Keeps `WatchState` across launches so a restart neither re-notifies old changes nor loses unseen highlights.
public struct StatePersistence: Sendable {
    private let fileURL: URL

    public init(fileURL: URL = StatePersistence.defaultURL) {
        self.fileURL = fileURL
    }

    public static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "PRWatcher/state.json")
    }

    public func load() -> WatchState {
        guard let data = try? Data(contentsOf: fileURL) else { return WatchState() }
        // A file that no longer decodes (e.g. after a model change) starts over with a fresh baseline.
        return (try? Self.decoder.decode(WatchState.self, from: data)) ?? WatchState()
    }

    public func save(_ state: WatchState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder.encode(state).write(to: fileURL, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
