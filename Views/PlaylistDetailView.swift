import SwiftData
import SwiftUI

struct PlaylistDetailView: View {
    let playlist: Playlist

    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Query private var allTracks: [Track]
    @State private var showAddTracks = false
    @State private var editMode: EditMode = .inactive
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showNotes = false
    @State private var notesText = ""

    private var orderedTracks: [Track] {
        let byID = Dictionary(uniqueKeysWithValues: allTracks.map { ($0.id, $0) })
        return playlist.trackIDs.compactMap { byID[$0] }
    }

    private var playableTracks: [PlayableTrack] {
        orderedTracks.compactMap { library.playableTrack(for: $0) }
    }

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            List {
                Section {
                    VStack(spacing: HorizonSpacing.x3) {
                        PlaylistArtworkMosaic(keys: orderedTracks.prefix(4).map(\.artworkKey), size: 104)
                        Text(playlist.name)
                            .font(HorizonTypography.title.font)
                            .foregroundStyle(palette.textPrimary.color)
                            .multilineTextAlignment(.center)
                        Text("\(orderedTracks.count) track\(orderedTracks.count == 1 ? "" : "s") · \(HorizonFormat.listeningTime(orderedTracks.reduce(0) { $0 + $1.duration }))")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textSecondary.color)
                        if !playlist.notes.isEmpty {
                            Text(playlist.notes)
                                .font(HorizonTypography.callout.font)
                                .foregroundStyle(palette.textSecondary.color)
                                .multilineTextAlignment(.center)
                                .lineSpacing(3)
                        }
                        HStack(spacing: HorizonSpacing.x2) {
                            Button {
                                play(shuffled: false)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            .disabled(orderedTracks.isEmpty)

                            Button {
                                play(shuffled: true)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            .disabled(orderedTracks.isEmpty)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, HorizonSpacing.x3)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                Section {
                    if orderedTracks.isEmpty {
                        HorizonEmptyState(
                            symbol: "music.note.list",
                            title: "Empty playlist",
                            message: "Add tracks from your library to start building this playlist."
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(orderedTracks) { track in
                            VStack(spacing: 0) {
                                TrackRow(track: track, showPlayCount: settings.showPlayCount, showDuration: settings.showDuration, showFormatBadge: false)
                                Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline).padding(.leading, 60)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { playTrack(track) }
                            .listRowInsets(EdgeInsets(top: 0, leading: HorizonSpacing.x4, bottom: 0, trailing: HorizonSpacing.x4))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                        .onDelete { offsets in
                            var ids = playlist.trackIDs
                            for offset in offsets.sorted(by: >) where ids.indices.contains(offset) {
                                ids.remove(at: offset)
                            }
                            playlist.trackIDs = ids
                            try? library.context.save()
                        }
                        .onMove { source, destination in
                            var ids = playlist.trackIDs
                            let moving = source.sorted().map { ids[$0] }
                            for index in source.sorted(by: >) { ids.remove(at: index) }
                            let adjusted = destination - source.filter { $0 < destination }.count
                            ids.insert(contentsOf: moving, at: min(max(adjusted, 0), ids.count))
                            playlist.trackIDs = ids
                            try? library.context.save()
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 16) }
            .environment(\.editMode, $editMode)
        }
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showAddTracks = true } label: { Label("Add Tracks", systemImage: "plus") }
                    Button { renameText = playlist.name; showRename = true } label: { Label("Rename", systemImage: "pencil") }
                    Button { notesText = playlist.notes; showNotes = true } label: { Label("Edit Notes", systemImage: "note.text") }
                    Button { playlist.pinned.toggle(); try? library.context.save() } label: { Label(playlist.pinned ? "Unpin" : "Pin", systemImage: "pin") }
                    Button { editMode = editMode == .active ? .inactive : .active } label: { Label("Reorder", systemImage: "arrow.up.arrow.down") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showAddTracks) {
            AddTracksToPlaylistSheet(playlist: playlist)
                .environmentObject(library)
                .environment(\.horizonPalette, palette)
        }
        .alert("Rename Playlist", isPresented: $showRename) {
            TextField("Name", text: $renameText)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { playlist.name = name; try? library.context.save() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Playlist Notes", isPresented: $showNotes) {
            TextField("Notes", text: $notesText)
            Button("Save") { playlist.notes = notesText; try? library.context.save() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func playTrack(_ track: Track) {
        guard let playable = library.playableTrack(for: track) else { return }
        let playables = playableTracks
        guard let index = playables.firstIndex(where: { $0.id == playable.id }) else { return }
        player.play(tracks: playables, startingAt: index)
    }

    private func play(shuffled: Bool) {
        let playables = playableTracks
        guard !playables.isEmpty else { return }
        if shuffled != player.isShuffled { player.toggleShuffle() }
        let index = shuffled ? Int.random(in: 0..<playables.count) : 0
        player.play(tracks: playables, startingAt: index)
    }
}

struct AddTracksToPlaylistSheet: View {
    let playlist: Playlist
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Track.title) private var tracks: [Track]
    @State private var searchText = ""

    private var availableTracks: [Track] {
        let existing = Set(playlist.trackIDs)
        return tracks.filter { !$0.isHidden && !existing.contains($0.id) && (searchText.isEmpty || TextNormalizer.matches(searchText, in: $0.searchableText)) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                VStack(spacing: 0) {
                    HorizonSearchField(placeholder: "Search library", text: $searchText)
                        .padding(.horizontal, HorizonSpacing.x4)
                        .padding(.vertical, HorizonSpacing.x2)
                    List {
                        ForEach(availableTracks) { track in
                            HStack(spacing: HorizonSpacing.x3) {
                                TrackRow(track: track, showPlayCount: false, showDuration: true, showFormatBadge: false)
                                Button {
                                    var ids = playlist.trackIDs
                                    if !ids.contains(track.id) { ids.append(track.id) }
                                    playlist.trackIDs = ids
                                    try? library.context.save()
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(palette.accentText.color)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add \(track.title)")
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: HorizonSpacing.x4, bottom: 0, trailing: HorizonSpacing.x4))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Add Tracks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}
