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
        .description("Dark smoked glass neumorphic player with convex dome art and transport controls.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular
        ])
    }
}

private extension Image {
    @ViewBuilder
    func rbResizedAccented(fullColor: Bool) -> some View {
        if #available(iOSApplicationExtension 18.0, *) {
            self.resizable()
                .widgetAccentedRenderingMode(fullColor ? .fullColor : .desaturated)
        } else {
            self.resizable()
        }
    }
}

struct RadioBlakeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    var entry: PlayerWidgetEntry

    private var isFullColor: Bool {
        renderingMode == .fullColor
    }

    private let iridescent = LinearGradient(
        colors: [
            Color(red: 0.11, green: 0.31, blue: 0.85),
            Color(red: 0.23, green: 0.51, blue: 0.96),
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
            widgetBackground
        }
    }

    // MARK: - Machined Dark Smoked Glass Slab (adapts cleanly to Clear Liquid Glass mode)
    @ViewBuilder
    private var widgetBackground: some View {
        if isFullColor {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.15, green: 0.17, blue: 0.22),
                        Color(red: 0.08, green: 0.09, blue: 0.12),
                        Color(red: 0.05, green: 0.06, blue: 0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Subtle etched glass RB watermark depth on Medium & Large
                if family == .systemMedium || family == .systemLarge {
                    Image("RBDarkMark")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: family == .systemLarge ? 250 : 190)
                        .opacity(0.08)
                        .offset(x: family == .systemMedium ? 72 : 0, y: family == .systemLarge ? 22 : 10)
                        .allowsHitTesting(false)
                }

                // Soft upper-left ambient glass sheen
                RadialGradient(
                    colors: [.white.opacity(0.085), .clear],
                    center: .topLeading,
                    startRadius: 4,
                    endRadius: family == .systemLarge ? 240 : 150
                )

                // Machined outer bevel frame (dual opposing rim lighting)
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.24), .white.opacity(0.04), .black.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
            }
        } else {
            // Clear / Tinted Liquid Glass mode: keep backdrop crystal clear with whisper-thin rim
            ContainerRelativeShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.32), .white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
    }

    // MARK: - Pronounced Neumorphic Recessed Socket + Convex Dew-Drop Dome
    private func convexDome(size: CGFloat) -> some View {
        ZStack {
            // Carved outer well (sunken into the solid sheet of glass)
            Circle()
                .fill(isFullColor ? Color(red: 0.04, green: 0.05, blue: 0.07).opacity(0.88) : .white.opacity(0.05))
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    isFullColor ? .black.opacity(0.85) : .white.opacity(0.08),
                                    isFullColor ? .white.opacity(0.22) : .white.opacity(0.34)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.8
                        )
                )
                .shadow(color: isFullColor ? .white.opacity(0.09) : .clear, radius: 3, x: 1.5, y: 1.5)
                .shadow(color: isFullColor ? .black.opacity(0.82) : .clear, radius: 6, x: -2, y: -2)

            // Raised convex glass bezel holding the artwork
            ZStack {
                if let img = entry.artworkImage {
                    // User preference: ALWAYS keep real album art in full color in EVERY mode!
                    Image(uiImage: img)
                        .rbResizedAccented(fullColor: true)
                        .scaledToFill()
                        .scaleEffect(1.06)
                        .rotationEffect(.degrees(entry.snapshot.rotationDegrees))
                        .animation(.easeInOut(duration: 0.65), value: entry.snapshot.rotationDegrees)
                } else if isFullColor {
                    Image("RBDark")
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(1.16)
                        .rotationEffect(.degrees(entry.snapshot.rotationDegrees))
                        .animation(.easeInOut(duration: 0.65), value: entry.snapshot.rotationDegrees)
                } else {
                    // Clear / Tinted Liquid Glass mode: transparent alpha-matted RB soundwave emblem
                    // so it renders crisply inside the glass dome with ZERO black square or disappearing logo.
                    Circle()
                        .fill(.white.opacity(0.06))
                    Image("RBDarkMark")
                        .rbResizedAccented(fullColor: false)
                        .scaledToFit()
                        .padding(size * 0.12)
                        .rotationEffect(.degrees(entry.snapshot.rotationDegrees))
                        .animation(.easeInOut(duration: 0.65), value: entry.snapshot.rotationDegrees)
                }

                // Natural single-pass dew-drop dome highlight & spherical depth
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white.opacity(isFullColor ? 0.22 : 0.28), .clear, .black.opacity(isFullColor ? 0.40 : 0.14)],
                            center: UnitPoint(x: 0.36, y: 0.24),
                            startRadius: 2,
                            endRadius: size * 0.56
                        )
                    )
                    .allowsHitTesting(false)

                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.48), .white.opacity(0.06), Color(red: 0.55, green: 0.36, blue: 0.96).opacity(isFullColor ? 0.30 : 0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.1
                    )
            }
            .clipShape(Circle())
            .padding(size * 0.065)
            .shadow(color: isFullColor ? .black.opacity(0.75) : .clear, radius: 7, x: 2, y: 4)
        }
        .frame(width: size, height: size)
    }

    // MARK: - Carved Progress Groove with Static Blue-Purple Iridescent Liquid
    private func progressBar(height: CGFloat) -> some View {
        let ratio = min(1.0, max(0.06, entry.snapshot.progress))
        return GeometryReader { geo in
            let fillW = max(height * 2.2, geo.size.width * ratio)
            ZStack(alignment: .leading) {
                // Recessed engraved channel
                Capsule()
                    .fill(isFullColor ? Color.black.opacity(0.60) : .white.opacity(0.12))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [isFullColor ? .black.opacity(0.85) : .clear, .white.opacity(0.16)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .frame(height: height)

                // Static blue-purple iridescent liquid fill
                Capsule()
                    .fill(iridescent)
                    .frame(width: fillW, height: height)
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.32), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: height * 0.45),
                        alignment: .top
                    )
                    .shadow(color: isFullColor ? Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.55) : .clear, radius: 4)
            }
        }
        .frame(height: height + 2)
    }

    // MARK: - Sculpted Neumorphic Transport Trench & Raised Glass Orbs
    private func transportRow(playSize: CGFloat, skipSize: CGFloat) -> some View {
        HStack(spacing: max(6, skipSize * 0.28)) {
            Button(intent: PreviousTrackIntent()) {
                neumorphicOrb(size: skipSize, accent: false) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: skipSize * 0.38, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)

            Button(intent: TogglePlayPauseIntent()) {
                neumorphicOrb(size: playSize, accent: true) {
                    Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: playSize * 0.38, weight: .bold))
                        .offset(x: entry.snapshot.isPlaying ? 0 : 1)
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.plain)

            Button(intent: NextTrackIntent()) {
                neumorphicOrb(size: skipSize, accent: false) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: skipSize * 0.38, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, max(6, skipSize * 0.24))
        .padding(.vertical, 5)
        .background(
            // Recessed capsule trench engraved into the glass sheet
            Capsule()
                .fill(isFullColor ? Color.black.opacity(0.46) : .white.opacity(0.06))
                .overlay(
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    isFullColor ? .black.opacity(0.80) : .white.opacity(0.10),
                                    .white.opacity(isFullColor ? 0.16 : 0.28)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.0
                        )
                )
                .shadow(color: isFullColor ? .white.opacity(0.05) : .clear, radius: 1, x: 0, y: 1)
        )
    }

    private func neumorphicOrb<Content: View>(size: CGFloat, accent: Bool, @ViewBuilder content: () -> Content) -> some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: accent
                            ? (isFullColor
                                ? [Color(red: 0.31, green: 0.32, blue: 0.72).opacity(0.62), Color(red: 0.12, green: 0.13, blue: 0.26).opacity(0.86)]
                                : [.white.opacity(0.28), .white.opacity(0.10)])
                            : (isFullColor
                                ? [Color(red: 0.22, green: 0.24, blue: 0.31).opacity(0.88), Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.92)]
                                : [.white.opacity(0.18), .white.opacity(0.06)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    accent ? Color(red: 0.72, green: 0.76, blue: 1.0).opacity(0.55) : .white.opacity(0.28),
                                    .black.opacity(isFullColor ? 0.50 : 0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                )
                // Raised dual opposing neumorphic shadows
                .shadow(color: isFullColor ? .black.opacity(0.75) : .clear, radius: accent ? 6 : 4, x: 2, y: 3)
                .shadow(color: isFullColor ? .white.opacity(0.10) : .clear, radius: 3, x: -1.5, y: -1.5)
                .shadow(color: (isFullColor && accent) ? Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.38) : .clear, radius: 8)

            content()
        }
        .frame(width: size, height: size)
    }

    // MARK: - Small (2×2)
    private var smallView: some View {
        VStack(spacing: 6) {
            convexDome(size: 62)
            VStack(spacing: 1) {
                Text(entry.snapshot.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.96))
                    .lineLimit(1)
                    .padding(.bottom, 0.5)
                Text(entry.snapshot.artist)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(1)
            }
            transportRow(playSize: 27, skipSize: 22)
        }
        .padding(8)
    }

    // MARK: - Medium (4×2)
    private var mediumView: some View {
        HStack(spacing: 14) {
            convexDome(size: 108)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.snapshot.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .padding(.bottom, 1)
                    Text(entry.snapshot.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(1)
                }

                progressBar(height: 4)

                transportRow(playSize: 38, skipSize: 30)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    // MARK: - Large (4×4)
    private var largeView: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 2)
            convexDome(size: 160)
            VStack(spacing: 3) {
                Text(entry.snapshot.title)
                    .font(.system(size: 20.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.96))
                    .lineLimit(1)
                    .padding(.bottom, 1)
                Text(entry.snapshot.artist)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(1)
            }

            progressBar(height: 4.5)
                .padding(.horizontal, 12)

            transportRow(playSize: 48, skipSize: 38)
            Spacer(minLength: 2)
        }
        .padding(16)
    }

    // MARK: - Lock Screen Accessories
    private var circularAccessory: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 18, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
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
