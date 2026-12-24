import AppIntents
import Foundation

// AudioPlaybackIntent executes directly inside the main RadioBlake process
// so Play/Pause, Previous, and Next work from Home Screen widgets and iOS 18+
// Control Center controls even on a free Apple ID without App Groups.

public struct TogglePlayPauseIntent: AudioPlaybackIntent {
    public static var title: LocalizedStringResource = "Play or Pause"
    public static var description = IntentDescription("Plays or pauses Radio Blake playback.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            AudioPlayerManager.shared.togglePlayPause()
        }
        #endif
        return .result()
    }
}

public struct NextTrackIntent: AudioPlaybackIntent {
    public static var title: LocalizedStringResource = "Next Track"
    public static var description = IntentDescription("Skips to the next item in Radio Blake.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            AudioPlayerManager.shared.nextItem()
        }
        #endif
        return .result()
    }
}

public struct PreviousTrackIntent: AudioPlaybackIntent {
    public static var title: LocalizedStringResource = "Previous Track"
    public static var description = IntentDescription("Returns to the previous item in Radio Blake.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            AudioPlayerManager.shared.previousItem()
        }
        #endif
        return .result()
    }
}

public struct OpenRadioBlakeIntent: AppIntent {
    public static var title: LocalizedStringResource = "Open Radio Blake"
    public static var description = IntentDescription("Opens the Radio Blake player.")
    public static var openAppWhenRun: Bool = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        return .result()
    }
}
