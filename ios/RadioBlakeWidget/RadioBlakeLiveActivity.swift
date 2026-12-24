import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct RadioBlakeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RadioBlakeAttributes.self) { context in
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Image("RBDark")
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(1.16)
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.8))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(context.state.artist)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.60))
                            .lineLimit(1)
                    }
                    Spacer()

                    HStack(spacing: 8) {
                        Button(intent: PreviousTrackIntent()) {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)

                        Button(intent: TogglePlayPauseIntent()) {
                            Image(systemName: context.state.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.42)))
                        }
                        .buttonStyle(.plain)

                        Button(intent: NextTrackIntent()) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12)).frame(height: 3.5)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.11, green: 0.31, blue: 0.85),
                                        Color(red: 0.39, green: 0.40, blue: 0.95),
                                        Color(red: 0.58, green: 0.20, blue: 0.92)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, geo.size.width * min(1, max(0, context.state.progress))), height: 3.5)
                    }
                }
                .frame(height: 4)
            }
            .padding(14)
            .activityBackgroundTint(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.92))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            // iPhone 12 Pro Max uses the notch Lock Screen banner above; minimal Dynamic Island stub for newer phones
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image("RBDark").resizable().scaledToFill().frame(width: 36, height: 36).clipShape(Circle())
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading) {
                        Text(context.state.title).font(.headline).lineLimit(1)
                        Text(context.state.artist).font(.caption).opacity(0.7).lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: "music.note")
            } compactTrailing: {
                Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
            } minimal: {
                Image(systemName: "music.note")
            }
        }
    }
}
