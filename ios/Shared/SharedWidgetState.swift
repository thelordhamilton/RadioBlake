import Foundation

// When signed with a paid Apple Developer account ($99/yr), add the App Group
// entitlement `group.com.thelordhamilton.radioblake` to both RadioBlake and
// RadioBlakeWidget targets in ios/project.yml. Home Screen widgets and Control
// Center controls immediately sync live track title, artist, album art,
// play/pause symbol state, and discrete disc rotation angles.
//
// On a free Apple ID (Sideloadly), App Groups cannot be provisioned, so
// UserDefaults(suiteName:) safely returns nil and default artwork / controls
// remain crisp and interactive via AudioPlaybackIntent.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String
    public var isPlaying: Bool
    public var progress: Double
    public var artworkFilename: String?
    public var rotationDegrees: Double

    public init(
        title: String,
        artist: String,
        isPlaying: Bool,
        progress: Double,
        artworkFilename: String?,
        rotationDegrees: Double = 0
    ) {
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.progress = progress
        self.artworkFilename = artworkFilename
        self.rotationDegrees = rotationDegrees
    }

    public static let placeholder = WidgetSnapshot(
        title: "Radio Blake",
        artist: "Ready to play",
        isPlaying: false,
        progress: 0,
        artworkFilename: nil,
        rotationDegrees: 0
    )
}

public enum SharedWidgetState {
    public static let appGroupID = "group.com.thelordhamilton.radioblake"
    private static let key = "rb_widget_snapshot_v2"

    public static var isAppGroupAvailable: Bool {
        UserDefaults(suiteName: appGroupID) != nil
    }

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
