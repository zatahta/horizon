import SwiftData
import SwiftUI

struct PlaylistsView: View {
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Query(sort: \Playlist.name) private var playlists: [Playlist]
    @Query(sort: \SmartPlaylist.createdAt) private var smartPlaylists: [SmartPlaylist]
    @Query private var tracks: [Track]
    @State private var segment = 0
    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""
    @State private var showCreateSmart = false
    @State private var showDeletePlaylist: Playlist?

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("Section", selection: $segment) {
                        Text("Playlist").tag(0)
                        Text("Smart").tag(1)
                        Text("Statistics").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, HorizonSpacing.x4)
                    .padding(.vertical, HorizonSpacing.x2)

                    switch segment {
                    case 0:
                        playlistList
                    case 1:
                        smartList
                    default:
                        StatsView()
                    }
                }
            }
            .navigationTitle("Playlists")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if segment == 0 {
                        Button {
                            newPlaylistName = ""
                            showCreatePlaylist = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New playlist")
                    } else if segment == 1 {
                        Button {
                            showCreateSmart = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New smart playlist")
                    }
                }
            }
            .alert("New Playlist", isPresented: $showCreatePlaylist) {
                TextField("Playlist name", text: $newPlaylistName)
                Button("Create") { createPlaylist() }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showCreateSmart) {
                SmartPlaylistEditorView()
                    .environmentObject(library)
                    .environment(\.horizonPalette, palette)
            }
            .confirmationDialog(
                "Delete playlist “\(showDeletePlaylist?.name ?? "")”?",
                isPresented: Binding(get: { showDeletePlaylist != nil }, set: { if !$0 { showDeletePlaylist = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete Playlist", role: .destructive) {
                    if let playlist = showDeletePlaylist {
                        library.context.delete(playlist)
                        try? library.context.save()
                    }
                    showDeletePlaylist = nil
                }
                Button("Cancel", role: .cancel) { showDeletePlaylist = nil }
            }
        }
    }

    private var playlistList: some View {
        ScrollView {
            LazyVStack(spacing: HorizonSpacing.x2) {
                if playlists.isEmpty {
                    HorizonEmptyState(
                        symbol: "text.line.first.and.arrowtriangle.forward",
                        title: "No playlists yet",
                        message: "Create a playlist with the + button, or add tracks from the Tracks tab."
                    )
                } else {
                    ForEach(playlists.sorted { left, right in
                        if left.pinned != right.pinned { return left.pinned && !right.pinned }
                        return left.name.localizedCaseInsensitiveCompare(right.name) == .orderedAscending
                    }) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlist: playlist)
                        } label: {
                            HStack(spacing: HorizonSpacing.x3) {
                                PlaylistArtworkMosaic(keys: artworkKeys(for: playlist), size: 56)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: HorizonSpacing.x1) {
                                        if playlist.pinned {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(palette.accentText.color)
                                        }
                                        Text(playlist.name)
                                            .font(HorizonTypography.body.font.weight(.semibold))
                                            .foregroundStyle(palette.textPrimary.color)
                                            .lineLimit(1)
                                    }
                                    Text("\(playlist.trackIDs.count) track\(playlist.trackIDs.count == 1 ? "" : "s")")
                                        .font(HorizonTypography.footnote.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                    if !playlist.notes.isEmpty {
                                        Text(playlist.notes)
                                            .font(HorizonTypography.caption.font)
                                            .foregroundStyle(palette.textTertiary.color)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.textTertiary.color)
                            }
                            .padding(.vertical, HorizonSpacing.x2)
                            .padding(.horizontal, HorizonSpacing.x3)
                            .background(
                                RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                                    .fill(palette.surface.color)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                                    .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                playlist.pinned.toggle()
                                try? library.context.save()
                            } label: {
                                Label(playlist.pinned ? "Unpin" : "Pin", systemImage: "pin")
                            }
                            Button(role: .destructive) {
                                showDeletePlaylist = playlist
                            } label: {
                                Label("Delete Playlist", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, HorizonSpacing.x4)
            .padding(.top, HorizonSpacing.x2)
            .padding(.bottom, 150)
        }
    }

    private var smartList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                HorizonSectionHeader(title: "Built-in")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: HorizonSpacing.x3) {
                    smartCard(title: "Favorites", symbol: "heart.fill", filter: .favorites)
                    smartCard(title: "Most Played", symbol: "chart.bar.fill", filter: .mostPlayed)
                    smartCard(title: "Recently Added", symbol: "clock.fill", filter: .recentlyAdded)
                    smartCard(title: "Hi-Res / Lossless", symbol: "waveform.path", filter: .hiRes)
                }

                HorizonSectionHeader(title: "Custom Rules")
                if smartPlaylists.isEmpty {
                    Text("Create a smart playlist with the + button. Rules can combine favorites, ratings, play counts, format quality, and text matches.")
                        .font(HorizonTypography.callout.font)
                        .foregroundStyle(palette.textSecondary.color)
                        .padding(.horizontal, HorizonSpacing.x1)
                } else {
                    ForEach(smartPlaylists) { smart in
                        NavigationLink {
                            TrackCollectionView(title: smart.name, subtitle: "\(smart.rules.count) rule(s)", filter: .smart(smart.id))
                        } label: {
                            HStack(spacing: HorizonSpacing.x3) {
                                Image(systemName: "wand.and.stars")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(palette.accentText.color)
                                    .frame(width: 40, height: 40)
                                    .background(RoundedRectangle(cornerRadius: HorizonRadius.small, style: .continuous).fill(palette.surface.color))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(smart.name)
                                        .font(HorizonTypography.body.font.weight(.semibold))
                                        .foregroundStyle(palette.textPrimary.color)
                                    Text(smart.rules.map(\.summary).joined(separator: " · "))
                                        .font(HorizonTypography.caption.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                        .lineLimit(2)
                                }
                                Spacer()
                            }
                            .padding(HorizonSpacing.x3)
                            .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                library.context.delete(smart)
                                try? library.context.save()
                            } label: {
                                Label("Delete Smart Playlist", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, HorizonSpacing.x4)
            .padding(.top, HorizonSpacing.x2)
            .padding(.bottom, 150)
        }
    }

    private func smartCard(title: String, symbol: String, filter: TrackCollectionFilter) -> some View {
        NavigationLink {
            TrackCollectionView(title: title, filter: filter)
        } label: {
            VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentText.color)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.canvas.color))
                Text(title)
                    .font(HorizonTypography.callout.font.weight(.semibold))
                    .foregroundStyle(palette.textPrimary.color)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(HorizonSpacing.x3)
            .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
        }
        .buttonStyle(.plain)
    }

    private func artworkKeys(for playlist: Playlist) -> [String?] {
        let byID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
        return playlist.trackIDs.prefix(4).compactMap { byID[$0]?.artworkKey }
    }

    private func createPlaylist() {
        let name = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let playlist = Playlist(name: name)
        library.context.insert(playlist)
        try? library.context.save()
        newPlaylistName = ""
    }
}
