import SwiftData
import SwiftUI

struct AddToPlaylistSheet: View {
    let trackIDs: [UUID]
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Playlist.name) private var playlists: [Playlist]
    @State private var newName = ""
    @State private var feedback: String?

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        HStack(spacing: HorizonSpacing.x2) {
                            TextField("New playlist name", text: $newName)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, HorizonSpacing.x3)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous)
                                        .fill(palette.surface.color)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous)
                                        .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
                                )
                            Button("Create") {
                                createAndAdd()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if let feedback {
                            Text(feedback)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.accentText.color)
                        }

                        if playlists.isEmpty {
                            Text("No playlists yet. Create one above to add these tracks.")
                                .font(HorizonTypography.callout.font)
                                .foregroundStyle(palette.textSecondary.color)
                                .padding(.top, HorizonSpacing.x4)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(playlists) { playlist in
                                    Button {
                                        add(to: playlist)
                                    } label: {
                                        HStack(spacing: HorizonSpacing.x3) {
                                            PlaylistArtworkMosaic(keys: Array(trackArtworkKeys(playlist).prefix(4)), size: 44)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(playlist.name)
                                                    .font(HorizonTypography.body.font.weight(.medium))
                                                    .foregroundStyle(palette.textPrimary.color)
                                                Text("\(playlist.trackIDs.count) track\(playlist.trackIDs.count == 1 ? "" : "s")")
                                                    .font(HorizonTypography.caption.font)
                                                    .foregroundStyle(palette.textSecondary.color)
                                            }
                                            Spacer()
                                            Image(systemName: containsAll(playlist) ? "checkmark.circle.fill" : "plus.circle")
                                                .foregroundStyle(containsAll(playlist) ? palette.accentText.color : palette.textTertiary.color)
                                        }
                                        .padding(.vertical, HorizonSpacing.x2)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(containsAll(playlist))
                                    Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline)
                                }
                            }
                        }
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func containsAll(_ playlist: Playlist) -> Bool {
        let ids = Set(playlist.trackIDs)
        return trackIDs.allSatisfy { ids.contains($0) }
    }

    private func trackArtworkKeys(_ playlist: Playlist) -> [String?] {
        let tracks = library.allTracks()
        let byID = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) })
        return playlist.trackIDs.compactMap { byID[$0]?.artworkKey }
    }

    private func add(to playlist: Playlist) {
        var ids = playlist.trackIDs
        for id in trackIDs where !ids.contains(id) {
            ids.append(id)
        }
        playlist.trackIDs = ids
        try? library.context.save()
        feedback = "Added to \(playlist.name)."
    }

    private func createAndAdd() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let playlist = Playlist(name: name, trackIDs: trackIDs)
        library.context.insert(playlist)
        try? library.context.save()
        newName = ""
        feedback = "Created \(name) and added \(trackIDs.count) track(s)."
    }
}

struct EditTrackView: View {
    let track: Track
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var artist = ""
    @State private var album = ""
    @State private var albumArtist = ""
    @State private var composer = ""
    @State private var genre = ""
    @State private var grouping = ""
    @State private var yearText = ""
    @State private var trackNumberText = ""
    @State private var discNumberText = ""
    @State private var rating = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Tags") {
                    TextField("Title", text: $title)
                    TextField("Artist", text: $artist)
                    TextField("Album", text: $album)
                    TextField("Album Artist", text: $albumArtist)
                    TextField("Composer", text: $composer)
                    TextField("Genre", text: $genre)
                    TextField("Grouping / Work", text: $grouping)
                }
                Section("Numbers") {
                    TextField("Year", text: $yearText).keyboardType(.numberPad)
                    TextField("Track", text: $trackNumberText).keyboardType(.numberPad)
                    TextField("Disc", text: $discNumberText).keyboardType(.numberPad)
                }
                Section("Rating") {
                    StarRatingView(rating: rating, onSelect: { rating = $0 }, size: 22)
                }
                Section {
                    Text("Changes are saved to Horizon's library database. Original files are not rewritten.")
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textSecondary.color)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.color)
            .navigationTitle("Edit Metadata")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        title = track.title
        artist = track.artist
        album = track.album
        albumArtist = track.albumArtist
        composer = track.composer
        genre = track.genre
        grouping = track.grouping
        yearText = track.year.map(String.init) ?? ""
        trackNumberText = track.trackNumber.map(String.init) ?? ""
        discNumberText = track.discNumber.map(String.init) ?? ""
        rating = track.rating
    }

    private func save() {
        library.updateMetadata(
            track: track,
            title: title,
            artist: artist,
            album: album,
            albumArtist: albumArtist,
            composer: composer,
            genre: genre,
            grouping: grouping,
            year: Int(yearText),
            trackNumber: Int(trackNumberText),
            discNumber: Int(discNumberText),
            rating: rating
        )
        dismiss()
    }
}
