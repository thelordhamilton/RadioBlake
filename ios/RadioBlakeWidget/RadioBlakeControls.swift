import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Playback State Value Provider
@available(iOSApplicationExtension 18.0, *)
struct PlayStateControlProvider: ControlValueProvider {
    typealias Value = Bool

    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        SharedWidgetState.load().isPlaying
    }
}

@available(iOSApplicationExtension 18.0, *)
struct NowPlayingControlProvider: ControlValueProvider {
    typealias Value = WidgetSnapshot

    var previewValue: WidgetSnapshot { .placeholder }

    func currentValue() async throws -> WidgetSnapshot {
        SharedWidgetState.load()
    }
}

// MARK: - Play / Pause Control (adapts automatically across 1x1, 2x1, and 2x2 sizes)
@available(iOSApplicationExtension 18.0, *)
struct RadioBlakePlayPauseControl: ControlWidget {
    static let kind = "com.thelordhamilton.radioblake.control.playpause"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: PlayStateControlProvider()) { isPlaying in
            ControlWidgetButton(action: TogglePlayPauseIntent()) {
                Label(
                    isPlaying ? "Pause" : "Play",
                    systemImage: isPlaying ? "pause.fill" : "play.fill"
                )
            }
        }
        .displayName("Radio Blake Play/Pause")
        .description("Play or pause Radio Blake from Control Center or the Lock Screen.")
    }
}

// MARK: - Next Track Control
@available(iOSApplicationExtension 18.0, *)
struct RadioBlakeNextControl: ControlWidget {
    static let kind = "com.thelordhamilton.radioblake.control.next"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: NextTrackIntent()) {
                Label("Next Track", systemImage: "forward.end.fill")
            }
        }
        .displayName("Radio Blake Next")
        .description("Skip to the next item in Radio Blake.")
    }
}

// MARK: - Previous Track Control
@available(iOSApplicationExtension 18.0, *)
struct RadioBlakePreviousControl: ControlWidget {
    static let kind = "com.thelordhamilton.radioblake.control.prev"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: PreviousTrackIntent()) {
                Label("Previous Track", systemImage: "backward.end.fill")
            }
        }
        .displayName("Radio Blake Previous")
        .description("Go back to the previous item in Radio Blake.")
    }
}

// MARK: - Open / Now Playing Launcher Control (shows track info in 2x1 / 2x2 sizes when App Group active)
@available(iOSApplicationExtension 18.0, *)
struct RadioBlakeOpenControl: ControlWidget {
    static let kind = "com.thelordhamilton.radioblake.control.open"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: NowPlayingControlProvider()) { snap in
            ControlWidgetButton(action: OpenRadioBlakeIntent()) {
                Label(
                    snap.title,
                    systemImage: snap.isPlaying ? "waveform" : "waveform.circle.fill"
                )
            }
        }
        .displayName("Radio Blake")
        .description("Open Radio Blake and show the active track title when expanded.")
    }
}
