import ActivityKit
import AVFoundation
import Foundation
import MediaPlayer
import SwiftUI
import UIKit
import WidgetKit

enum RepeatMode: Int, CaseIterable {
    case off = 0
    case all = 1
    case one = 2
}

@MainActor
final class AudioPlayerManager: ObservableObject {
    static let shared = AudioPlayerManager()

    @Published var currentItem: MediaItem?
    @Published var queue: [MediaItem] = []
    @Published var isPlaying: Bool = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var volume: Float = 0.85 {
        didSet { player.volume = volume }
    }
    @Published var isShuffle: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var hapticsEnabled: Bool = true
    @Published var vizEnabled: Bool = true {
        didSet {
            if vizEnabled, isPlaying, let item = currentItem, !item.isVideo {
                spectrum.start { [weak self] in
                    guard let self else { return 0 }
                    return CMTimeGetSeconds(self.player.currentTime())
                }
            } else {
                spectrum.stop()
            }
        }
    }

    let player = AVPlayer()
    let spectrum = AudioSpectrumAnalyzer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var currentActivity: Activity<RadioBlakeAttributes>?

    private init() {
        configureAudioSession()
        configureRemoteCommands()
        observeTime()
        player.volume = volume
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("AudioSession error: \(error)")
        }
    }

    private func configureRemoteCommands() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        cc.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        cc.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        cc.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextItem() }
            return .success
        }
        cc.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousItem() }
            return .success
        }
        cc.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let ev = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: ev.positionTime) }
            return .success
        }
    }

    private func observeTime() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let secs = CMTimeGetSeconds(time)
                if secs.isFinite {
                    self.currentTime = secs
                }
                if let itemDur = self.player.currentItem?.duration {
                    let d = CMTimeGetSeconds(itemDur)
                    if d.isFinite && d > 0 { self.duration = d }
                }
                self.updateNowPlayingInfo()
                self.updateLiveActivity()
            }
        }
    }

    func setQueue(_ items: [MediaItem]) {
        queue = items
        if currentItem == nil, let first = items.first {
            load(first, autoplay: false)
        }
    }

    func load(_ item: MediaItem, autoplay: Bool = true) {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        currentItem = item
        duration = item.duration
        currentTime = 0

        let avItem = AVPlayerItem(url: item.url)
        player.replaceCurrentItem(with: avItem)
        spectrum.load(url: item.url, isVideo: item.isVideo)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: avItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleEnded() }
        }

        if autoplay {
            play()
        } else {
            isPlaying = false
            updateNowPlayingInfo()
            syncWidgetState()
        }
    }

    func play() {
        guard currentItem != nil else {
            if let first = queue.first { load(first, autoplay: true) }
            return
        }
        player.play()
        isPlaying = true
        if vizEnabled, let item = currentItem, !item.isVideo {
            spectrum.start { [weak self] in
                guard let self else { return 0 }
                return CMTimeGetSeconds(self.player.currentTime())
            }
        } else {
            spectrum.stop()
        }
        triggerHaptic(.light)
        updateNowPlayingInfo()
        startOrUpdateLiveActivity()
        syncWidgetState()
    }

    func pause() {
        player.pause()
        isPlaying = false
        spectrum.stop()
        triggerHaptic(.light)
        updateNowPlayingInfo()
        updateLiveActivity()
        syncWidgetState()
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func seek(to time: TimeInterval) {
        let clamped = max(0, min(duration > 0 ? duration : time, time))
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        currentTime = clamped
        updateNowPlayingInfo()
        updateLiveActivity()
    }

    func skip(by seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    func nextItem() {
        guard !queue.isEmpty else { return }
        if isShuffle && queue.count > 1 {
            var pick = queue.randomElement()!
            if pick.id == currentItem?.id, let alt = queue.first(where: { $0.id != currentItem?.id }) {
                pick = alt
            }
            load(pick, autoplay: true)
            return
        }
        guard let cur = currentItem, let idx = queue.firstIndex(of: cur) else {
            load(queue[0], autoplay: true)
            return
        }
        let next = (idx + 1) % queue.count
        load(queue[next], autoplay: true)
        triggerHaptic(.medium)
    }

    func previousItem() {
        guard !queue.isEmpty else { return }
        if currentTime > 3.5 {
            seek(to: 0)
            return
        }
        guard let cur = currentItem, let idx = queue.firstIndex(of: cur) else {
            load(queue[0], autoplay: true)
            return
        }
        let prev = (idx - 1 + queue.count) % queue.count
        load(queue[prev], autoplay: true)
        triggerHaptic(.medium)
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off
        triggerHaptic(.light)
    }

    private func handleEnded() {
        if repeatMode == .one, let item = currentItem {
            seek(to: 0)
            play()
            _ = item
        } else {
            nextItem()
        }
    }

    func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func updateNowPlayingInfo() {
        guard let item = currentItem else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        let image = item.artworkImage ?? UIImage(named: "RBDark")
        if let image {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func syncWidgetState() {
        guard let item = currentItem else { return }
        let prog = duration > 0 ? min(1, max(0, currentTime / duration)) : 0
        let snap = WidgetSnapshot(
            title: item.title,
            artist: item.artist,
            isPlaying: isPlaying,
            progress: prog,
            artworkFilename: nil
        )
        SharedWidgetState.save(snap, artworkData: item.artworkData)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func startOrUpdateLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let item = currentItem else { return }
        let prog = duration > 0 ? min(1, max(0, currentTime / duration)) : 0
        let state = RadioBlakeAttributes.ContentState(
            title: item.title,
            artist: item.artist,
            isPlaying: isPlaying,
            progress: prog,
            elapsed: currentTime,
            duration: duration
        )
        if let existing = currentActivity {
            Task { await existing.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            let attrs = RadioBlakeAttributes(appName: "Radio Blake")
            currentActivity = try? Activity.request(
                attributes: attrs,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
        }
    }

    private func updateLiveActivity() {
        guard let existing = currentActivity, let item = currentItem else { return }
        let prog = duration > 0 ? min(1, max(0, currentTime / duration)) : 0
        let state = RadioBlakeAttributes.ContentState(
            title: item.title,
            artist: item.artist,
            isPlaying: isPlaying,
            progress: prog,
            elapsed: currentTime,
            duration: duration
        )
        Task { await existing.update(ActivityContent(state: state, staleDate: nil)) }
    }
}
