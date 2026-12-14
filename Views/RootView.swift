import SwiftUI

struct RootView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: HorizonTab = .tracks
    @State private var showNowPlaying = false

    private var appearance: HorizonAppearance { settings.appearance }
    private var palette: HorizonPalette { appearance.palette(for: systemColorScheme) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .tracks:
                    TracksView()
                case .playlists:
                    PlaylistsView()
                case .albums:
                    AlbumsView()
                case .importer:
                    ImportView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: HorizonSpacing.x2) {
                if player.currentTrack != nil {
                    MiniPlayerView(onOpen: { showNowPlaying = true })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                FloatingTabBar(selection: $selectedTab)
            }
            .padding(.horizontal, HorizonSpacing.x4)
            .padding(.bottom, HorizonSpacing.x1)
        }
        .background(palette.canvas.color.ignoresSafeArea())
        .environment(\.horizonPalette, palette)
        .tint(palette.accentText.color)
        .preferredColorScheme(appearance.colorScheme)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: player.currentTrack?.id)
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView()
                .environmentObject(player)
                .environmentObject(settings)
                .environmentObject(library)
                .environmentObject(lyrics)
                .environment(\.horizonPalette, palette)
        }
        .onAppear {
            library.rescanIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                library.rescanAvailability()
            } else if newPhase == .background {
                BackupService.automaticSnapshot(library: library, settings: settings)
            }
        }
        .onOpenURL { url in
            Task {
                await library.importFiles([url], mode: .copy)
            }
        }
    }

    @EnvironmentObject private var lyrics: LyricsService
}
