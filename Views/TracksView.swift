import SwiftData
import SwiftUI

enum TrackSortOption: String, CaseIterable, Identifiable {
    case title, artist, album, dateAdded, playCount, duration, quality

    var id: String { rawValue }

    var title: String {
        switch self {
        case .title: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .dateAdded: return "Date Added"
        case .playCount: return "Play Count"
        case .duration: return "Duration"
        case .quality: return "Bitrate / Sample Rate"
        }
    }
}

struct TracksView: View {
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Query(sort: \Track.title) private var allTracks: [Track]

    @State private var searchText = ""
    @State private var sortOption: TrackSortOption = .title
    @State private var isSelecting = false
    @State private var selectedIDs = Set<UUID>()
    @State private var playlistSheetIDs: [UUID]?
    @State private var editTrack: Track?
    @State private var askTrack: Track?
    @State private var deleteCandidate: Track?
    @State private var showDeleteSelectedConfirm = false

    private var visibleTracks: [Track] {
        let filtered = allTracks.filter { track in
            guard !track.isHidden else { return false }
            guard !searchText.isEmpty else { return true }
            return TextNormalizer.matches(searchText, in: track.searchableText)
        }
        switch sortOption {
        case .title:
            return filtered.sorted { TextNormalizer.sortTitle($0.title) < TextNormalizer.sortTitle($1.title) }
        case .artist:
            return filtered.sorted {
                let left = TextNormalizer.folded($0.artist)
                let right = TextNormalizer.folded($1.artist)
                if left != right { return left < right }
                return TextNormalizer.sortTitle($0.album) < TextNormalizer.sortTitle($1.album)
            }
        case .album:
            return filtered.sorted {
                let left = TextNormalizer.sortTitle($0.album)
                let right = TextNormalizer.sortTitle($1.album)
                if left != right { return left < right }
                if ($0.discNumber ?? 0) != ($1.discNumber ?? 0) { return ($0.discNumber ?? 0) < ($1.discNumber ?? 0) }
                return ($0.trackNumber ?? 0) < ($1.trackNumber ?? 0)
            }
        case .dateAdded:
            return filtered.sorted { $0.addedAt > $1.addedAt }
        case .playCount:
            return filtered.sorted {
                if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
                return TextNormalizer.sortTitle($0.title) < TextNormalizer.sortTitle($1.title)
            }
        case .duration:
            return filtered.sorted { $0.duration > $1.duration }
        case .quality:
            return filtered.sorted {
                if $0.sampleRate != $1.sampleRate { return $0.sampleRate > $1.sampleRate }
                return ($0.bitrateKbps ?? 0) > ($1.bitrateKbps ?? 0)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                List {
                    Section {
                        VStack(spacing: HorizonSpacing.x3) {
                            HorizonSearchField(placeholder: "Songs, artists, albums, lyrics", text: $searchText)
                            HStack(spacing: HorizonSpacing.x2) {
                                Button {
                                    shuffleAll()
                                } label: {
                                    HStack(spacing: HorizonSpacing.x2) {
                                        Image(systemName: "shuffle")
                                            .font(.system(size: 15, weight: .semibold))
                                        Text("Shuffle")
                                    }
                                }
                                .buttonStyle(HorizonPrimaryButtonStyle())
                                .disabled(visibleTracks.isEmpty)

                                Button {
                                    shuffleAll()
                                } label: {
                                    Image(systemName: "shuffle.circle")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundStyle(palette.textPrimary.color)
                                        .frame(width: 50, height: 50)
                                        .background(Circle().fill(palette.surface.color))
                                        .overlay(Circle().strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Shuffle library")
                                .disabled(visibleTracks.isEmpty)
                            }
                        }
                        .listRowInsets(EdgeInsets(top: HorizonSpacing.x2, leading: HorizonSpacing.x4, bottom: HorizonSpacing.x2, trailing: HorizonSpacing.x4))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }

                    if visibleTracks.isEmpty {
                        Section {
                            HorizonEmptyState(
                                symbol: allTracks.isEmpty ? "waveform" : "magnifyingglass",
                                title: allTracks.isEmpty ? "No music yet" : "No matches",
                                message: allTracks.isEmpty
                                    ? "Use the Import tab to add music from Files or Wi-Fi."
                                    : "Try a different title, artist, album, or lyric phrase."
                            )
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    } else {
                        Section {
                            ForEach(visibleTracks) { track in
                                trackRow(track)
                                    .listRowInsets(EdgeInsets(top: 0, leading: HorizonSpacing.x4, bottom: 0, trailing: HorizonSpacing.x4))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .safeAreaInset(edge: .bottom) {
                    Color.clear.frame(height: 128)
                }
            }
            .navigationTitle("Tracks")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isSelecting ? "Done" : "Select") {
                        isSelecting.toggle()
                        if !isSelecting { selectedIDs.removeAll() }
                    }
                    .fontWeight(isSelecting ? .semibold : .regular)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isSelecting {
                        selectionMenu
                    } else {
                        sortMenu
                    }
                }
            }
            .sheet(item: Binding(
                get: { playlistSheetIDs.map { PlaylistSelection(ids: $0) } },
                set: { if let value = $0 { playlistSheetIDs = value.ids } else { playlistSheetIDs = nil } }
            )) { selection in
                AddToPlaylistSheet(trackIDs: selection.ids)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editTrack) { track in
                EditTrackView(track: track)
            }
            .confirmationDialog(
                "Add “\(askTrack?.title ?? "")”",
                isPresented: Binding(get: { askTrack != nil }, set: { if !$0 { askTrack = nil } }),
                titleVisibility: .visible
            ) {
                Button("Replace Queue") { if let track = askTrack { playReplacing(track) }; askTrack = nil }
                Button("Play Next") { if let track = askTrack { playNext(track) }; askTrack = nil }
                Button("Add to Queue") { if let track = askTrack { addToQueue(track) }; askTrack = nil }
                Button("Edit Metadata") { editTrack = askTrack; askTrack = nil }
                Button("Cancel", role: .cancel) { askTrack = nil }
            }
            .confirmationDialog(
                "Delete \(selectedIDs.count) track(s)?",
                isPresented: $showDeleteSelectedConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete from Library", role: .destructive) { deleteSelected() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Copied files are removed from Horizon's private media folder. Linked files on external folders are left untouched.")
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $sortOption) {
                ForEach(TrackSortOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort tracks")
    }

    private var selectionMenu: some View {
        Menu {
            Button {
                playlistSheetIDs = Array(selectedIDs)
            } label: {
                Label("Add to Playlist", systemImage: "text.badge.plus")
            }
            Button {
                enqueueSelected(next: true)
            } label: {
                Label("Play Next", systemImage: "text.insert")
            }
            Button {
                enqueueSelected(next: false)
            } label: {
                Label("Add to Queue", systemImage: "text.append")
            }
            Button {
                for id in selectedIDs {
                    if let track = allTracks.first(where: { $0.id == id }) { track.isHidden = true }
                }
                try? library.context.save()
                selectedIDs.removeAll()
                isSelecting = false
            } label: {
                Label("Hide Tracks", systemImage: "eye.slash")
            }
            Button(role: .destructive) {
                showDeleteSelectedConfirm = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        } label: {
            Text(selectedIDs.isEmpty ? "Actions" : "\(selectedIDs.count) Selected")
                .fontWeight(.semibold)
        }
    }

    @ViewBuilder
    private func trackRow(_ track: Track) -> some View {
        VStack(spacing: 0) {
            TrackRow(
                track: track,
                showPlayCount: settings.showPlayCount,
                showDuration: settings.showDuration,
                showFormatBadge: false,
                isSelected: selectedIDs.contains(track.id),
                isSelectionMode: isSelecting
            )
            Rectangle()
                .fill(palette.hairline.color)
                .frame(height: HorizonStroke.hairline)
                .padding(.leading, isSelecting ? 75 : 60)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelecting {
                if selectedIDs.contains(track.id) { selectedIDs.remove(track.id) } else { selectedIDs.insert(track.id) }
            } else {
                handleTap(track)
            }
        }
        .contextMenu {
            Button {
                playNext(track)
            } label: {
                Label("Play Next", systemImage: "text.insert")
            }
            Button {
                addToQueue(track)
            } label: {
                Label("Add to Queue", systemImage: "text.append")
            }
            Button {
                playlistSheetIDs = [track.id]
            } label: {
                Label("Add to Playlist", systemImage: "text.badge.plus")
            }
            Button {
                library.toggleFavorite(track)
            } label: {
                Label(track.isFavorite ? "Remove Favorite" : "Favorite", systemImage: track.isFavorite ? "heart.slash" : "heart")
            }
            Menu {
                ForEach(1...5, id: \.self) { star in
                    Button("\(star) Star\(star == 1 ? "" : "s")") {
                        library.setRating(star, for: track)
                    }
                }
                Button("Clear Rating") { library.setRating(0, for: track) }
            } label: {
                Label("Rating", systemImage: "star")
            }
            Button {
                editTrack = track
            } label: {
                Label("Edit Metadata", systemImage: "pencil")
            }
            Button {
                library.toggleHidden(track)
            } label: {
                Label("Hide Track", systemImage: "eye.slash")
            }
            Button(role: .destructive) {
                deleteCandidate = track
            } label: {
                Label("Delete from Library", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                playNext(track)
            } label: {
                Label("Play Next", systemImage: "text.insert")
            }
            .tint(palette.accentText.color)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deleteCandidate = track
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                library.toggleHidden(track)
            } label: {
                Label("Hide", systemImage: "eye.slash")
            }
            .tint(palette.textSecondary.color)
            Button {
                library.toggleFavorite(track)
            } label: {
                Label("Favorite", systemImage: "heart")
            }
            .tint(palette.accentText.color)
        }
        .confirmationDialog(
            "Delete “\(deleteCandidate?.title ?? "")”?",
            isPresented: Binding(get: { deleteCandidate?.id == track.id }, set: { if !$0 && deleteCandidate?.id == track.id { deleteCandidate = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete from Library", role: .destructive) {
                if let candidate = deleteCandidate { library.deleteTrack(candidate) }
                deleteCandidate = nil
            }
            Button("Cancel", role: .cancel) { deleteCandidate = nil }
        } message: {
            Text("This removes the track from Horizon. Linked files outside the app are not deleted.")
        }
    }

    private func allPlayable() -> [PlayableTrack] {
        visibleTracks.compactMap { library.playableTrack(for: $0) }
    }

    private func handleTap(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else {
            library.lastScanMessage = "\(track.title) is offline. Reconnect the drive or relink the folder."
            return
        }
        let playables = allPlayable()
        guard let index = playables.firstIndex(where: { $0.id == playable.id }) else { return }
        switch settings.onTapBehavior {
        case .replaceContext:
            player.play(tracks: playables, startingAt: index)
        case .playNext:
            player.enqueuePlayNext(playable)
            if player.currentTrack == nil { player.play(tracks: [playable], startingAt: 0) }
        case .addToQueue:
            player.enqueueLast(playable)
            if player.currentTrack == nil { player.play(tracks: [playable], startingAt: 0) }
        case .ask:
            askTrack = track
        }
    }

    private func playReplacing(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else { return }
        let playables = allPlayable()
        guard let index = playables.firstIndex(where: { $0.id == playable.id }) else { return }
        player.play(tracks: playables, startingAt: index)
    }

    private func playNext(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else { return }
        player.enqueuePlayNext(playable)
    }

    private func addToQueue(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else { return }
        player.enqueueLast(playable)
    }

    private func shuffleAll() {
        let playables = allPlayable()
        guard !playables.isEmpty else { return }
        if !player.isShuffled { player.toggleShuffle() }
        let index = Int.random(in: 0..<playables.count)
        player.play(tracks: playables, startingAt: index)
    }

    private func enqueueSelected(next: Bool) {
        let tracks = visibleTracks.filter { selectedIDs.contains($0.id) }
        let playables = tracks.compactMap { library.playableTrack(for: $0) }
        if next {
            for playable in playables.reversed() { player.enqueuePlayNext(playable) }
        } else {
            for playable in playables { player.enqueueLast(playable) }
        }
        selectedIDs.removeAll()
        isSelecting = false
    }

    private func deleteSelected() {
        for id in selectedIDs {
            if let track = allTracks.first(where: { $0.id == id }) {
                library.deleteTrack(track)
            }
        }
        selectedIDs.removeAll()
        isSelecting = false
    }
}

private struct PlaylistSelection: Identifiable {
    let ids: [UUID]
    var id: String { ids.map(\.uuidString).joined(separator: ",") }
}
