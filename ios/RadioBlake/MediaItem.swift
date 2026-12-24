import Foundation
import UIKit

public struct MediaItem: Identifiable, Hashable {
    public let id: String
    public let url: URL
    public let title: String
    public let artist: String
    public let duration: TimeInterval
    public let isVideo: Bool
    public let artworkData: Data?

    public var artworkImage: UIImage? {
        guard let artworkData else { return nil }
        return UIImage(data: artworkData)
    }

    public var formattedDuration: String {
        guard duration.isFinite && duration > 0 else { return "0:00" }
        let total = Int(duration)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
