import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class LibraryStore: ObservableObject {
    @Published var items: [MediaItem] = []
    @Published var isScanning = false

    private let audioExts: Set<String> = ["mp3", "m4a", "aac", "wav", "flac", "ogg", "alac"]
    private let videoExts: Set<String> = ["mp4", "mov", "m4v"]
    private let coverNames: [String] = [
        "cover.jpg", "cover.jpeg", "cover.png",
        "folder.jpg", "folder.jpeg", "folder.png",
        "album.jpg", "album.png", "front.jpg", "front.png", "artwork.jpg", "artwork.png"
    ]

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    init() {
        ensureReadmeInDocuments()
        Task { await scanLibrary() }
    }

    private func ensureReadmeInDocuments() {
        let readmeURL = documentsURL.appendingPathComponent("PUT MEDIA FILES HERE.txt")
        if !FileManager.default.fileExists(atPath: readmeURL.path) {
            let text = """
            RADIO BLAKE — MEDIA FOLDER

            Place your audio (.mp3, .m4a, .wav, .flac, .aac) or video (.mp4, .mov, .m4v) files here.
            Radio Blake reads this folder automatically.
            """
            try? text.write(to: readmeURL, atomically: true, encoding: .utf8)
        }
    }

    func scanLibrary() async {
        isScanning = true
        defer { isScanning = false }

        let root = documentsURL
        let fm = FileManager.default
        let validExts = audioExts.union(videoExts)

        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            items = []
            return
        }

        var fileURLs: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            let ext = url.pathExtension.lowercased()
            if validExts.contains(ext) {
                fileURLs.append(url)
            }
        }

        var loaded: [MediaItem] = []
        for url in fileURLs {
            let item = await loadMetadata(for: url, root: root)
            loaded.append(item)
        }

        items = loaded.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    private func loadMetadata(for url: URL, root: URL) async -> MediaItem {
        let ext = url.pathExtension.lowercased()
        let isVideo = videoExts.contains(ext)
        let fallback = parseFilenameFallback(url)

        var title = fallback.title
        var artist = isVideo && fallback.artist == "Unknown Artist" ? "Video" : fallback.artist
        var duration: TimeInterval = 0
        var artworkData: Data? = nil

        let asset = AVURLAsset(url: url)
        if let dur = try? await asset.load(.duration) {
            let secs = CMTimeGetSeconds(dur)
            if secs.isFinite && secs > 0 {
                duration = secs
            }
        }

        if let metadata = try? await asset.load(.commonMetadata) {
            for entry in metadata {
                guard let key = entry.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let val = try? await entry.load(.stringValue), !val.trimmingCharacters(in: .whitespaces).isEmpty {
                        title = val.trimmingCharacters(in: .whitespaces)
                    }
                case .commonKeyArtist:
                    if let val = try? await entry.load(.stringValue), !val.trimmingCharacters(in: .whitespaces).isEmpty {
                        artist = val.trimmingCharacters(in: .whitespaces)
                    }
                case .commonKeyArtwork:
                    if let data = try? await entry.load(.dataValue), !data.isEmpty {
                        artworkData = data
                    }
                default:
                    break
                }
            }
        }

        if artworkData == nil && !isVideo {
            artworkData = findSidecarCover(nextTo: url, root: root)
        }

        return MediaItem(
            id: url.path,
            url: url,
            title: title,
            artist: artist,
            duration: duration,
            isVideo: isVideo,
            artworkData: artworkData
        )
    }

    private func findSidecarCover(nextTo fileURL: URL, root: URL) -> Data? {
        let folder = fileURL.deletingLastPathComponent()
        if folder.standardizedFileURL == root.standardizedFileURL { return nil }
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return nil }
        let map = Dictionary(uniqueKeysWithValues: names.map { ($0.lowercased(), $0) })
        for candidate in coverNames {
            if let hit = map[candidate] {
                let target = folder.appendingPathComponent(hit)
                if let data = try? Data(contentsOf: target), data.count <= 10 * 1024 * 1024 {
                    return data
                }
            }
        }
        return nil
    }

    private func parseFilenameFallback(_ url: URL) -> (artist: String, title: String) {
        let stem = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespaces)
        let separators = [" - ", " – ", " — "]
        for sep in separators {
            if let range = stem.range(of: sep) {
                let a = String(stem[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let t = String(stem[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !a.isEmpty && !t.isEmpty {
                    return (a, t)
                }
            }
        }
        return ("Unknown Artist", stem.isEmpty ? "Untitled" : stem)
    }
}
