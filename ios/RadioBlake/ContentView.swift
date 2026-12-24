import AVKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: AudioPlayerManager

    @State private var showLibrary = false
    @State private var showSettings = false
    @State private var spinAngle: Double = 0
    @State private var isDraggingSeek = false
    @State private var dragSeekRatio: Double = 0

    private let iridescent = LinearGradient(
        colors: [
            Color(red: 0.11, green: 0.31, blue: 0.85),
            Color(red: 0.23, green: 0.51, blue: 0.96),
            Color(red: 0.39, green: 0.40, blue: 0.95),
            Color(red: 0.58, green: 0.20, blue: 0.92),
            Color(red: 0.22, green: 0.74, blue: 0.97)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ZStack {
            // Full-bleed dark smoked optical glass backdrop
            LinearGradient(
                colors: [Color(red: 0.13, green: 0.15, blue: 0.19), Color(red: 0.06, green: 0.07, blue: 0.09)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Image("RBDark")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 420)
                .opacity(0.18)
                .blendMode(.screen)
                .mask(
                    RadialGradient(
                        colors: [.black, .black.opacity(0.4), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 220
                    )
                )
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                SoundwaveWordmark(isPlaying: player.isPlaying, enabled: player.vizEnabled)
                    .padding(.top, 10)
                    .padding(.horizontal, 20)

                Spacer(minLength: 10)

                // Dew-drop convex glass dome (audio) or smoked glass video frame
                if let item = player.currentItem, item.isVideo {
                    VideoPlayer(player: player.player)
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .padding(5)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(.white.opacity(0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(.white.opacity(0.18), lineWidth: 0.8)
                                )
                        )
                        .shadow(color: .black.opacity(0.7), radius: 26, y: 14)
                        .padding(.horizontal, 24)
                } else {
                    convexGlassDome
                        .padding(.horizontal, 36)
                }

                Spacer(minLength: 14)

                // Floating editorial title & artist (generous line space so p/g/y/q/j never clip)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.currentItem?.title ?? "Radio Blake")
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.95))
                            .lineLimit(1)
                            .padding(.bottom, 2)

                        Text(player.currentItem?.artist ?? "Add media to Files › Radio Blake")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    Spacer()
                    radialProgressRing
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 16)

                // Precision blue-purple iridescent liquid scrubber
                scrubberBar
                    .padding(.horizontal, 26)
                    .padding(.bottom, 18)

                // Slim textbook dark neumorphic transport deck
                transportDeck
                    .padding(.horizontal, 26)
                    .padding(.bottom, 18)

                // Minimal bottom Library pull bar
                Button {
                    player.triggerHaptic(.light)
                    showLibrary = true
                } label: {
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(.white.opacity(0.28))
                            .frame(width: 28, height: 2.5)
                        HStack {
                            Text("Library")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                            Spacer()
                            Text("\(library.items.count) \(library.items.count == 1 ? "item" : "items")")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.38))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .frame(width: 232)
                    .background(
                        Capsule()
                            .fill(.white.opacity(0.06))
                            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.75))
                    )
                    .shadow(color: .black.opacity(0.6), radius: 14, y: 6)
                }
                .padding(.bottom, 14)
            }
        }
        .onChange(of: library.items) { _, newItems in
            player.setQueue(newItems)
        }
        .onAppear {
            player.setQueue(library.items)
        }
        .sheet(isPresented: $showLibrary) {
            LibrarySheet(showSettings: $showSettings)
                .environmentObject(library)
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .environmentObject(library)
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
    }

    private var convexGlassDome: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let activeSpin = player.isPlaying ? context.date.timeIntervalSinceReferenceDate * 15 : spinAngle
            ZStack {
                // Soft colored caustic glow underneath
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.30, green: 0.56, blue: 0.96).opacity(player.isPlaying ? 0.36 : 0.18), .clear],
                            center: .center,
                            startRadius: 40,
                            endRadius: 155
                        )
                    )
                    .blur(radius: 24)

                // Outer machined dark glass socket
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.08), .black.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 0.85))
                    .shadow(color: .black.opacity(0.78), radius: 26, x: 12, y: 16)
                    .shadow(color: .white.opacity(0.04), radius: 14, x: -6, y: -6)
                    .overlay(
                        ZStack {
                            if let uiImage = player.currentItem?.artworkImage {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .scaleEffect(1.04)
                                    .rotationEffect(.degrees(activeSpin))
                            } else {
                                Image("RBDark")
                                    .resizable()
                                    .scaledToFill()
                                    .scaleEffect(1.16)
                                    .rotationEffect(.degrees(activeSpin))
                            }

                            // Subtle dew-drop spherical depth & highlight
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [.white.opacity(0.12), .clear, .black.opacity(0.36)],
                                        center: UnitPoint(x: 0.44, y: 0.38),
                                        startRadius: 12,
                                        endRadius: 136
                                    )
                                )

                            Ellipse()
                                .fill(
                                    LinearGradient(
                                        colors: [.white.opacity(0.34), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: 150, height: 68)
                                .offset(y: -76)
                                .blendMode(.screen)

                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [.white.opacity(0.45), .white.opacity(0.05), Color(red: 0.55, green: 0.36, blue: 0.96).opacity(0.24)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.2
                                )
                        }
                        .clipShape(Circle())
                        .padding(9)
                    )
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 280)
        }
    }

    private var radialProgressRing: some View {
        let ratio = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0
        return ZStack {
            Circle()
                .fill(.white.opacity(0.035))
                .overlay(Circle().stroke(.white.opacity(0.10), lineWidth: 0.75))
            Circle()
                .stroke(.white.opacity(0.08), lineWidth: 2.2)
                .padding(5)
            Circle()
                .trim(from: 0, to: ratio)
                .stroke(iridescent, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(5)
            Text(formatSec(player.currentTime))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.64))
        }
        .frame(width: 48, height: 48)
    }

    private var scrubberBar: some View {
        let dur = max(player.duration, 0.01)
        let ratio = isDraggingSeek ? dragSeekRatio : min(1, max(0, player.currentTime / dur))

        return VStack(spacing: 7) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.46))
                        .frame(height: 5)
                    Capsule()
                        .fill(iridescent)
                        .frame(width: max(0, geo.size.width * ratio), height: 5)
                        .shadow(color: Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.55), radius: 8)
                    Circle()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 13, height: 13)
                        .shadow(color: Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.6), radius: 6)
                        .offset(x: max(0, min(geo.size.width - 13, geo.size.width * ratio - 6.5)))
                }
                .frame(height: 20)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingSeek = true
                            dragSeekRatio = min(1, max(0, value.location.x / max(1, geo.size.width)))
                        }
                        .onEnded { value in
                            let r = min(1, max(0, value.location.x / max(1, geo.size.width)))
                            player.seek(to: r * player.duration)
                            isDraggingSeek = false
                        }
                )
            }
            .frame(height: 20)

            HStack {
                Text(formatSec(isDraggingSeek ? dragSeekRatio * player.duration : player.currentTime))
                Spacer()
                Text(formatSec(player.duration))
            }
            .font(.system(size: 10.5).monospacedDigit())
            .foregroundStyle(.white.opacity(0.36))
        }
    }

    private var transportDeck: some View {
        HStack {
            Button {
                player.isShuffle.toggle()
                player.triggerHaptic(.light)
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(player.isShuffle ? Color(red: 0.65, green: 0.70, blue: 0.99) : .white.opacity(0.36))
                    .frame(width: 34, height: 34)
            }

            Spacer()

            Button { player.previousItem() } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 42, height: 42)
                    .background(
                        Circle()
                            .fill(.white.opacity(0.06))
                            .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 0.75))
                    )
                    .shadow(color: .black.opacity(0.6), radius: 8, y: 4)
            }

            Spacer()

            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20))
                    .offset(x: player.isPlaying ? 0 : 1.5)
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [.white.opacity(0.18), Color(red: 0.31, green: 0.27, blue: 0.90).opacity(0.24), .black.opacity(0.45)],
                                    center: UnitPoint(x: 0.32, y: 0.26),
                                    startRadius: 2,
                                    endRadius: 34
                                )
                            )
                            .overlay(Circle().stroke(.white.opacity(0.26), lineWidth: 0.85))
                    )
                    .shadow(color: Color(red: 0.39, green: 0.40, blue: 0.95).opacity(0.3), radius: 14)
            }

            Spacer()

            Button { player.nextItem() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 42, height: 42)
                    .background(
                        Circle()
                            .fill(.white.opacity(0.06))
                            .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 0.75))
                    )
                    .shadow(color: .black.opacity(0.6), radius: 8, y: 4)
            }

            Spacer()

            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(player.repeatMode != .off ? Color(red: 0.65, green: 0.70, blue: 0.99) : .white.opacity(0.36))
                    .frame(width: 34, height: 34)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 76)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.38))
                .overlay(Capsule().stroke(.white.opacity(0.07), lineWidth: 0.75))
        )
    }

    private func formatSec(_ s: TimeInterval) -> String {
        guard s.isFinite && s > 0 else { return "0:00" }
        let total = Int(s)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct LibrarySheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss
    @Binding var showSettings: Bool

    @State private var filter = 0 // 0=All, 1=Audio, 2=Video
    @State private var sortByArtist = false
    @State private var search = ""

    private var filtered: [MediaItem] {
        var list = library.items
        if filter == 1 { list = list.filter { !$0.isVideo } }
        if filter == 2 { list = list.filter { $0.isVideo } }
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            let q = search.lowercased()
            list = list.filter { $0.title.lowercased().contains(q) || $0.artist.lowercased().contains(q) }
        }
        return list.sorted { a, b in
            if sortByArtist {
                let c = a.artist.localizedCaseInsensitiveCompare(b.artist)
                return c == .orderedSame ? a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending : c == .orderedAscending
            }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.09, blue: 0.12).ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack {
                        Picker("Filter", selection: $filter) {
                            Text("All").tag(0)
                            Text("Audio").tag(1)
                            Text("Video").tag(2)
                        }
                        .pickerStyle(.segmented)

                        Picker("Sort", selection: $sortByArtist) {
                            Text("Title").tag(false)
                            Text("Artist").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 132)
                    }
                    .padding(.horizontal)

                    if filtered.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Text("Your Radio Blake folder is empty")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("Place audio or video files inside Files › On My iPhone › Radio Blake.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.5))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 36)
                        }
                        Spacer()
                    } else {
                        List(filtered) { item in
                            Button {
                                player.setQueue(filtered)
                                player.load(item, autoplay: true)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    Group {
                                        if let img = item.artworkImage {
                                            Image(uiImage: img).resizable().scaledToFill()
                                        } else {
                                            Image("RBDark").resizable().scaledToFill().scaleEffect(1.16)
                                        }
                                    }
                                    .frame(width: item.isVideo ? 50 : 40, height: item.isVideo ? 32 : 40)
                                    .clipShape(item.isVideo ? AnyShape(RoundedRectangle(cornerRadius: 8)) : AnyShape(Circle()))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundStyle(player.currentItem?.id == item.id ? Color(red: 0.77, green: 0.71, blue: 0.99) : .white)
                                            .lineLimit(1)
                                        Text(item.artist)
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white.opacity(0.45))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(item.formattedDuration)
                                        .font(.system(size: 11).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                            }
                            .listRowBackground(Color.clear)
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $search, prompt: "Search title or artist")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: AudioPlayerManager

    var body: some View {
        NavigationStack {
            Form {
                Section("Experience") {
                    Toggle("Tactile Glass Feedback", isOn: $player.hapticsEnabled)
                    Toggle("Live Soundwave Wordmark", isOn: $player.vizEnabled)
                }
                Section("Media Folder") {
                    Text("All audio and video files in your library populate automatically from Files › On My iPhone › Radio Blake.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Rescan Library") {
                        Task { await library.scanLibrary() }
                    }
                }
                Section("About") {
                    HStack(spacing: 12) {
                        Image("RBDark")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading) {
                            Text("Radio Blake").font(.headline)
                            Text("Dark Smoked Liquid Glass").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
            .navigationTitle("Settings")
        }
    }
}
