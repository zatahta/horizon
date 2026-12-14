import SwiftData
import SwiftUI

enum TrackCollectionFilter: Equatable {
    case favorites
    case mostPlayed
    case recentlyAdded
    case hiRes
    case album(String, String)
    case artist(String)
    case genre(String)
    case composer(String)
    case folder(String, Bool)
    case smart(UUID)
}

struct TrackCollectionView: View {
    let title: String
    var subtitle: String = ""
    let filter: TrackCollectionFilter

    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Query(sort: \Track.title) private var allTracks: [Track]
    @Query private var smartPlaylists: [SmartPlaylist]
    @State private var playlistSheetIDs: [UUID]?
    @State private var editTrack: Track?
    @State private var searchText = ""

    private var tracks: [Track] {
        let base: [Track]
        switch filter {
        case .favorites:
            base = allTracks.filter { $0.isFavorite && !$0.isHidden }
        case .mostPlayed:
            base = allTracks.filter { !$0.isHidden }.sorted { $0.playCount > $1.playCount }
        case .recentlyAdded:
            base = allTracks.filter { !$0.isHidden }.sorted { $0.addedAt > $1.addedAt }
        case .hiRes:
            base = allTracks.filter { $0.isHiRes && !$0.isHidden }
        case .album(let album, let artist):
            base = allTracks.filter { $0.album == album && $0.albumArtist == artist && !$0.isHidden }
                .sorted {
                    if ($0.discNumber ?? 0) != ($1.discNumber ?? 0) { return ($0.discNumber ?? 0) < ($1.discNumber ?? 0) }
                    if ($0.trackNumber ?? 0) != ($1.trackNumber ?? 0) { return ($0.trackNumber ?? 0) < ($1.trackNumber ?? 0) }
                    return $0.title < $1.title
                }
        case .artist(let artist):
            base = allTracks.filter { $0.artist == artist && !$0.isHidden }
                .sorted { TextNormalizer.sortTitle($0.album) < TextNormalizer.sortTitle($1.album) }
        case .genre(let genre):
            base = allTracks.filter { $0.genre == genre && !$0.isHidden }
        case .composer(let composer):
            base = allTracks.filter { $0.composer == composer && !$0.isHidden }
        case .folder(let path, let recursive):
            base = allTracks.filter { track in
                guard !track.isHidden else { return false }
                if recursive {
                    return track.folderPath == path || track.folderPath.hasPrefix(path + "/")
                }
                return track.folderPath == path
            }
        case .smart(let id):
            if let smart = smartPlaylists.first(where: { $0.id == id }) {
                base = allTracks.filter { !$0.isHidden && smart.matches($0) }
            } else {
                base = []
            }
        }
        guard !searchText.isEmpty else { return base }
        return base.filter { TextNormalizer.matches(searchText, in: $0.searchableText) }
    }

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            List {
                Section {
                    VStack(spacing: HorizonSpacing.x3) {
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.textSecondary.color)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HorizonSearchField(placeholder: "Search in collection", text: $searchText)
                        HStack(spacing: HorizonSpacing.x2) {
                            Button {
                                playCollection(shuffled: false)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            .disabled(tracks.isEmpty)

                            Button {
                                playCollection(shuffled: true)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            .disabled(tracks.isEmpty)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: HorizonSpacing.x2, leading: HorizonSpacing.x4, bottom: HorizonSpacing.x2, trailing: HorizonSpacing.x4))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                Section {
                    if tracks.isEmpty {
                        HorizonEmptyState(
                            symbol: "music.note.list",
                            title: "Nothing here yet",
                            message: searchText.isEmpty ? "Tracks added to the library will show up in this collection automatically." : "No tracks match that search."
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(tracks) { track in
                            VStack(spacing: 0) {
                                TrackRow(
                                    track: track,
                                    showPlayCount: settings.showPlayCount,
                                    showDuration: settings.showDuration,
                                    showFormatBadge: true
                                )
                                Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline).padding(.leading, 60)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { play(track) }
                            .contextMenu {
                                Button { playNext(track) } label: { Label("Play Next", systemImage: "text.insert") }
                                Button { addToQueue(track) } label: { Label("Add to Queue", systemImage: "text.append") }
                                Button { playlistSheetIDs = [track.id] } label: { Label("Add to Playlist", systemImage: "text.badge.plus") }
                                Button { library.toggleFavorite(track) } label: { Label(track.isFavorite ? "Unfavorite" : "Favorite", systemImage: "heart") }
                                Button { editTrack = track } label: { Label("Edit Metadata", systemImage: "pencil") }
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: HorizonSpacing.x4, bottom: 0, trailing: HorizonSpacing.x4))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 16) }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(
            get: { playlistSheetIDs.map { PlaylistIds(ids: $0) } },
            set: { if let value = $0 { playlistSheetIDs = value.ids } else { playlistSheetIDs = nil } }
        )) { selection in
            AddToPlaylistSheet(trackIDs: selection.ids)
                .environmentObject(library)
                .environment(\.horizonPalette, palette)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $editTrack) { track in
            EditTrackView(track: track)
                .environmentObject(library)
                .environment(\.horizonPalette, palette)
        }
    }

    private func playableTracks() -> [PlayableTrack] {
        tracks.compactMap { library.playableTrack(for: $0) }
    }

    private func play(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else { return }
        let playables = playableTracks()
        guard let index = playables.firstIndex(where: { $0.id == playable.id }) else { return }
        player.play(tracks: playables, startingAt: index)
    }

    private func playCollection(shuffled: Bool) {
        let playables = playableTracks()
        guard !playables.isEmpty else { return }
        if shuffled {
            if !player.isShuffled { player.toggleShuffle() }
            player.play(tracks: playables, startingAt: Int.random(in: 0..<playables.count))
        } else {
            if player.isShuffled { player.toggleShuffle() }
            player.play(tracks: playables, startingAt: 0)
        }
    }

    private func playNext(_ track: Track) {
        if let playable = library.playableTrack(for: track) { player.enqueuePlayNext(playable) }
    }

    private func addToQueue(_ track: Track) {
        if let playable = library.playableTrack(for: track) { player.enqueueLast(playable) }
    }
}

private struct PlaylistIds: Identifiable {
    let ids: [UUID]
    var id: String { ids.map(\.uuidString).joined(separator: ",") }
}
