import ActivityKit
import Foundation

public struct RadioBlakeAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var title: String
        public var artist: String
        public var isPlaying: Bool
        public var progress: Double // 0...1
        public var elapsed: TimeInterval
        public var duration: TimeInterval

        public init(
            title: String,
            artist: String,
            isPlaying: Bool,
            progress: Double = 0,
            elapsed: TimeInterval = 0,
            duration: TimeInterval = 0
        ) {
            self.title = title
            self.artist = artist
            self.isPlaying = isPlaying
            self.progress = progress
            self.elapsed = elapsed
            self.duration = duration
        }
    }

    public var appName: String

    public init(appName: String = "Radio Blake") {
        self.appName = appName
    }
}
