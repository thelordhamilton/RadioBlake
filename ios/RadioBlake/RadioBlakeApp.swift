import SwiftUI

@main
struct RadioBlakeApp: App {
    @StateObject private var library = LibraryStore()
    @StateObject private var player = AudioPlayerManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(player)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    guard url.scheme == "radioblake" else { return }
                    if url.host == "play" {
                        player.play()
                    } else if url.host == "toggle" {
                        player.togglePlayPause()
                    }
                }
        }
    }
}
