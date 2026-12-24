import Foundation

// Ready for future paid Apple Developer App Groups without requiring them today.
// On a free Apple ID (Sideloadly), no App Group entitlement is embedded, so
// UserDefaults(suiteName:) safely returns nil and defaults are displayed cleanly.
public struct WidgetSnapshot: Codable, Equatable {
    public var title: String
    public var artist: String
    public var isPlaying: Bool
    public var progress: Double
    public var artworkFilename: String?

    public static let placeholder = WidgetSnapshot(
        title: "Radio Blake",
        artist: "Ready to play",
        isPlaying: false,
        progress: 0,
        artworkFilename: nil
    )
}

public enum SharedWidgetState {
    public static let appGroupID = "group.com.thelordhamilton.radioblake"
    private static let key = "rb_widget_snapshot_v1"

    public static func save(_ snapshot: WidgetSnapshot, artworkData: Data? = nil) {
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return }
        var mutable = snapshot
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID),
           let data = artworkData {
            let fileURL = container.appendingPathComponent("current_cover.jpg")
            try? data.write(to: fileURL, options: .atomic)
            mutable.artworkFilename = "current_cover.jpg"
        }
        if let encoded = try? JSONEncoder().encode(mutable) {
            defaults.set(encoded, forKey: key)
        }
    }

    public static func load() -> WidgetSnapshot {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = defaults.data(forKey: key),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .placeholder
        }
        return snap
    }

    public static func loadArtworkData() -> Data? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        let url = container.appendingPathComponent("current_cover.jpg")
        return try? Data(contentsOf: url)
    }
}
