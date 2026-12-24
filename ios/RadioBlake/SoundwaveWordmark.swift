import SwiftUI

struct SoundwaveWordmark: View {
    @ObservedObject var spectrum: AudioSpectrumAnalyzer
    var isPlaying: Bool
    var enabled: Bool

    private let chars = AudioSpectrumAnalyzer.wordChars
    private let barCount = AudioSpectrumAnalyzer.sideCount

    private var active: Bool {
        isPlaying && enabled
    }

    var body: some View {
        HStack(spacing: 10) {
            waveSide(mirrored: true)

            HStack(spacing: 3.6) {
                ForEach(Array(chars.enumerated()), id: \.offset) { idx, ch in
                    if ch == " " {
                        Spacer().frame(width: 6)
                    } else {
                        let energy = active && idx < spectrum.letterLevels.count ? spectrum.letterLevels[idx] : 0
                        let scaleY = active ? 1.0 + energy * 0.44 : 1.0
                        let scaleX = active ? 1.0 + energy * 0.05 : 1.0
                        let glowColor = idx < 5
                            ? Color(red: 0.38, green: 0.65, blue: 0.98)
                            : Color(red: 0.65, green: 0.55, blue: 0.98)

                        Text(String(ch))
                            .font(.system(size: 16.5, weight: .bold))
                            .fixedSize()
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.58, green: 0.77, blue: 0.99),
                                        Color.white,
                                        Color(red: 0.77, green: 0.71, blue: 0.99)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
                            .shadow(
                                color: active && energy > 0.08 ? glowColor.opacity(0.72) : .clear,
                                radius: active ? energy * 10 : 0
                            )
                    }
                }
            }
            .layoutPriority(1)

            waveSide(mirrored: false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 46)
    }

    private func waveSide(mirrored: Bool) -> some View {
        HStack(spacing: 2.2) {
            ForEach(0..<barCount, id: \.self) { i in
                // Index 0 sits closest to the wordmark and tapers gently outward
                let barIdx = mirrored ? (barCount - 1 - i) : i
                let energy = active && barIdx < spectrum.sideLevels.count ? spectrum.sideLevels[barIdx] : 0
                let taper = max(0.18, 1.0 - (Double(barIdx) / Double(barCount)) * 0.72)
                let height = active
                    ? max(2.4, energy * 30.0 * taper + 2.4)
                    : 2.0
                let opacity = active
                    ? min(1.0, (0.28 + energy * 0.72) * taper)
                    : 0.22 * taper

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.38, green: 0.65, blue: 0.98),
                                Color.white.opacity(0.95),
                                Color(red: 0.65, green: 0.55, blue: 0.98)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 2, height: height)
                    .opacity(opacity)
            }
        }
    }
}
