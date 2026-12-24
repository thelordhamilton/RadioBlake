import SwiftUI

struct SoundwaveWordmark: View {
    var isPlaying: Bool
    var enabled: Bool

    private let barCount = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 10) {
                waveSide(time: t, seed: 0)
                Text("RADIO BLAKE")
                    .font(.system(size: 16, weight: .bold, design: .default))
                    .tracking(4.2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Color(red: 0.56, green: 0.80, blue: 0.99),
                                Color.white,
                                Color(red: 0.66, green: 0.55, blue: 0.98)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .shadow(color: Color(red: 0.39, green: 0.40, blue: 0.95).opacity(isPlaying ? 0.55 : 0.25), radius: 8)
                waveSide(time: t, seed: 4.1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
        }
    }

    private func waveSide(time: TimeInterval, seed: Double) -> some View {
        HStack(spacing: 2.5) {
            ForEach(0..<barCount, id: \.self) { i in
                let dist = abs(Double(i) / Double(barCount - 1) - 0.5) * 2
                let taper = max(0.22, 1.0 - pow(dist, 1.9))
                let active = isPlaying && enabled
                let wave = 0.5 + 0.5 * sin(time * (active ? 5.6 : 1.5) + Double(i) * 0.55 + seed)
                let height = (active ? 28.0 : 12.0) * taper * (0.38 + 0.62 * wave)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.39, green: 0.77, blue: 0.98),
                                Color.white.opacity(0.95),
                                Color(red: 0.65, green: 0.54, blue: 0.98)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 2, height: max(3, height))
                    .opacity(active ? 0.92 : 0.52)
            }
        }
    }
}
