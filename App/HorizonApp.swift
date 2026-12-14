import SwiftData
import SwiftUI

@main
struct HorizonApp: App {
    private let container: ModelContainer
    @StateObject private var diagnostics: DiagnosticsLog
    @StateObject private var settings: SettingsStore
    @StateObject private var library: LibraryService
    @StateObject private var player: AudioPlayerService
    @StateObject private var lyrics: LyricsService
    @StateObject private var wifiTransfer: WiFiTransferService

    init() {
        let schema = Schema([
            Track.self,
            Playlist.self,
            SmartPlaylist.self,
            PlayEvent.self,
            SavedBookmark.self,
            SavedLoop.self
        ])
        let configuration = ModelConfiguration(schema: schema)
        let modelContainer: ModelContainer
        do {
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            let memoryConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            modelContainer = try! ModelContainer(for: schema, configurations: [memoryConfiguration])
        }
        container = modelContainer

        let diagnostics = DiagnosticsLog()
        let settings = SettingsStore()
        let library = LibraryService(container: modelContainer, diagnostics: diagnostics)
        let player = AudioPlayerService(settings: settings, library: library)

        _diagnostics = StateObject(wrappedValue: diagnostics)
        _settings = StateObject(wrappedValue: settings)
        _library = StateObject(wrappedValue: library)
        _player = StateObject(wrappedValue: player)
        _lyrics = StateObject(wrappedValue: LyricsService())
        _wifiTransfer = StateObject(wrappedValue: WiFiTransferService())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(diagnostics)
                .environmentObject(settings)
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(lyrics)
                .environmentObject(wifiTransfer)
        }
        .modelContainer(container)
    }
}
