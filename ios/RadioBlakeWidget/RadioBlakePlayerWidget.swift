import AppIntents
import SwiftUI
import WidgetKit

struct PlayerWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let artworkImage: UIImage?
}

struct PlayerWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlayerWidgetEntry {
        PlayerWidgetEntry(date: .now, snapshot: .placeholder, artworkImage: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlayerWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlayerWidgetEntry>) -> Void) {
        let entry = loadEntry()
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func loadEntry() -> PlayerWidgetEntry {
        let snap = SharedWidgetState.load()
        let img = SharedWidgetState.loadArtworkData().flatMap { UIImage(data: $0) }
        return PlayerWidgetEntry(date: .now, snapshot: snap, artworkImage: img)
    }
}

struct RadioBlakePlayerWidget: Widget {
    let kind = "RadioBlakePlayerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlayerWidgetProvider()) { entry in
            RadioBlakeWidgetView(entry: entry)
        }
        .configurationDisplayName("Radio Blake")
        .description("Dark smoked glass player with album art, track info, and playback controls.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular
        ])
    }
}

struct RadioBlakeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PlayerWidgetEntry

    private let bg = LinearGradient(
        colors: [Color(red: 0.14, green: 0.16, blue: 0.21), Color(red: 0.06, green: 0.07, blue: 0.10)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    private let iridescent = LinearGradient(
        colors: [
            Color(red: 0.11, green: 0.31, blue: 0.85),
            Color(red: 0.39, green: 0.40, blue: 0.95),
            Color(red: 0.58, green: 0.20, blue: 0.92)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .systemLarge:
                largeView
            case .accessoryCircular:
                circularAccessory
            case .accessoryRectangular:
                rectangularAccessory
            default:
                mediumView
            }
        }
        .containerBackground(for: .widget) {
            bg
        }
    }

    private func convexDome(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.12), .black.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 0.8))

            Group {
                if let img = entry.artworkImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(1.04)
                } else {
                    Image("RBDark")
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(1.16)
                }
            }
            .clipShape(Circle())
            .padding(3.5)
            .overlay(
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white.opacity(0.24), .clear, .black.opacity(0.35)],
                            center: UnitPoint(x: 0.38, y: 0.26),
                            startRadius: 2,
                            endRadius: size * 0.52
                        )
                    )
                    .padding(3.5)
            )
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.6), radius: 8, y: 4)
    }

    private func transportRow(playSize: CGFloat, skipSize: CGFloat) -> some View {
        HStack(spacing: 8) {
            Button(intent: PreviousTrackIntent()) {
                Image(systemName: "backward.fill")
                    .font(.system(size: skipSize * 0.4))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: skipSize, height: skipSize)
                    .background(Circle().fill(.white.opacity(0.08)))
                    .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 0.7))
            }
            .buttonStyle(.plain)

            Button(intent: TogglePlayPauseIntent()) {
                Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: playSize * 0.4))
                    .foregroundStyle(.white)
                    .frame(width: playSize, height: playSize)
                    .background(
                        Circle()
                            .fill(Color(red: 0.31, green: 0.27, blue: 0.90).opacity(0.36))
                            .overlay(Circle().stroke(Color(red: 0.65, green: 0.70, blue: 0.99).opacity(0.36), lineWidth: 0.8))
                    )
            }
            .buttonStyle(.plain)

            Button(intent: NextTrackIntent()) {
                Image(systemName: "forward.fill")
                    .font(.system(size: skipSize * 0.4))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: skipSize, height: skipSize)
                    .background(Circle().fill(.white.opacity(0.08)))
                    .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Capsule().fill(.black.opacity(0.35)))
    }

    private var smallView: some View {
        VStack(spacing: 6) {
            convexDome(size: 62)
            VStack(spacing: 1) {
                Text(entry.snapshot.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(entry.snapshot.artist)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            transportRow(playSize: 26, skipSize: 22)
        }
        .padding(8)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            convexDome(size: 108)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.snapshot.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.snapshot.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(1)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.black.opacity(0.46)).frame(height: 3.5)
                        Capsule()
                            .fill(iridescent)
                            .frame(width: max(8, geo.size.width * max(0.08, entry.snapshot.progress)), height: 3.5)
                    }
                }
                .frame(height: 6)

                transportRow(playSize: 36, skipSize: 28)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    private var largeView: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 4)
            convexDome(size: 156)
            VStack(spacing: 3) {
                Text(entry.snapshot.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(entry.snapshot.artist)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(1)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.black.opacity(0.46)).frame(height: 4)
                    Capsule()
                        .fill(iridescent)
                        .frame(width: max(12, geo.size.width * max(0.06, entry.snapshot.progress)), height: 4)
                }
            }
            .frame(height: 6)
            .padding(.horizontal, 12)

            transportRow(playSize: 48, skipSize: 38)
            Spacer(minLength: 4)
        }
        .padding(16)
    }

    private var circularAccessory: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 18, weight: .semibold))
        }
    }

    private var rectangularAccessory: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.snapshot.title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Text(entry.snapshot.artist)
                .font(.system(size: 11))
                .opacity(0.75)
                .lineLimit(1)
        }
    }
}
