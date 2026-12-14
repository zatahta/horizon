import SwiftData
import SwiftUI

enum AlbumSegment: String, CaseIterable, Identifiable {
    case album = "Album"
    case artist = "Artist"
    case genre = "Genre"
    case composer = "Composer"
    case folder = "Folder"

    var id: String { rawValue }
}

private struct AlbumGroup: Identifiable {
    let title: String
    let artist: String
    let year: Int?
    let artworkKey: String?
    let trackCount: Int
    var id: String { "\(title)|\(artist)" }
}

private struct NamedGroup: Identifiable {
    let name: String
    let count: Int
    let artworkKey: String?
    var id: String { name }
}

struct AlbumsView: View {
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Query(sort: \Track.title) private var allTracks: [Track]
    @State private var segment: AlbumSegment = .album
    @State private var searchText = ""

    private var visibleTracks: [Track] {
        allTracks.filter { !$0.isHidden }
    }

    private var albumGroups: [AlbumGroup] {
        var groups: [String: [Track]] = [:]
        for track in visibleTracks {
            let key = "\(track.album)|\(track.albumArtist)"
            groups[key, default: []].append(track)
        }
        let mapped = groups.map { key, tracks -> AlbumGroup in
            let first = tracks.first
            return AlbumGroup(
                title: first?.album ?? "Unknown Album",
                artist: first?.albumArtist ?? "Unknown Artist",
                year: first?.year,
                artworkKey: tracks.first(where: { $0.artworkKey != nil })?.artworkKey,
                trackCount: tracks.count
            )
        }
        let filtered = searchText.isEmpty ? mapped : mapped.filter {
            TextNormalizer.matches(searchText, in: "\($0.title) \($0.artist)")
        }
        return filtered.sorted { TextNormalizer.sortTitle($0.title) < TextNormalizer.sortTitle($1.title) }
    }

    private var artistGroups: [NamedGroup] {
        let groups = Dictionary(grouping: visibleTracks, by: \.artist)
        let mapped = groups.map { name, tracks in
            NamedGroup(name: name, count: tracks.count, artworkKey: tracks.first(where: { $0.artworkKey != nil })?.artworkKey)
        }
        let filtered = searchText.isEmpty ? mapped : mapped.filter { TextNormalizer.matches(searchText, in: $0.name) }
        return filtered.sorted { TextNormalizer.sortTitle($0.name) < TextNormalizer.sortTitle($1.name) }
    }

    private var genreGroups: [NamedGroup] {
        let groups = Dictionary(grouping: visibleTracks, by: \.genre)
        let mapped = groups.map { name, tracks in
            NamedGroup(name: name, count: tracks.count, artworkKey: tracks.first(where: { $0.artworkKey != nil })?.artworkKey)
        }
        let filtered = searchText.isEmpty ? mapped : mapped.filter { TextNormalizer.matches(searchText, in: $0.name) }
        return filtered.sorted { $0.name < $1.name }
    }

    private var composerGroups: [NamedGroup] {
        let withComposer = visibleTracks.filter { !$0.composer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let groups = Dictionary(grouping: withComposer, by: \.composer)
        let mapped = groups.map { name, tracks in
            NamedGroup(name: name, count: tracks.count, artworkKey: tracks.first(where: { $0.artworkKey != nil })?.artworkKey)
        }
        let filtered = searchText.isEmpty ? mapped : mapped.filter { TextNormalizer.matches(searchText, in: $0.name) }
        return filtered.sorted { TextNormalizer.sortTitle($0.name) < TextNormalizer.sortTitle($1.name) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: HorizonSpacing.x4) {
                        HorizonSearchField(placeholder: "Search albums, artists, genres", text: $searchText)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: HorizonSpacing.x2) {
                                ForEach(AlbumSegment.allCases) { item in
                                    Button {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                            segment = item
                                        }
                                    } label: {
                                        Text(item.rawValue)
                                            .font(HorizonTypography.callout.font.weight(segment == item ? .semibold : .regular))
                                            .foregroundStyle(segment == item ? palette.onAccent.color : palette.textSecondary.color)
                                            .padding(.horizontal, HorizonSpacing.x3)
                                            .frame(height: 34)
                                            .background(
                                                Capsule(style: .continuous)
                                                    .fill(segment == item ? palette.accentFill.color : palette.surface.color)
                                            )
                                            .overlay(
                                                Capsule(style: .continuous)
                                                    .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        switch segment {
                        case .album:
                            albumGrid
                        case .artist:
                            namedList(artistGroups, destination: { item in
                                TrackCollectionView(title: item.name, subtitle: "\(item.count) track(s)", filter: .artist(item.name))
                            })
                        case .genre:
                            namedList(genreGroups, destination: { item in
                                TrackCollectionView(title: item.name, subtitle: "\(item.count) track(s)", filter: .genre(item.name))
                            })
                        case .composer:
                            if composerGroups.isEmpty {
                                HorizonEmptyState(symbol: "music.quarternote.3", title: "No composers yet", message: "Composer tags from your imported files appear here.")
                            } else {
                                namedList(composerGroups, destination: { item in
                                    TrackCollectionView(title: item.name, subtitle: "\(item.count) track(s)", filter: .composer(item.name))
                                })
                            }
                        case .folder:
                            FolderBrowserView(path: "")
                        }
                    }
                    .padding(.horizontal, HorizonSpacing.x4)
                    .padding(.top, HorizonSpacing.x2)
                    .padding(.bottom, 150)
                }
            }
            .navigationTitle("Albums")
        }
    }

    private var albumGrid: some View {
        Group {
            if albumGroups.isEmpty {
                HorizonEmptyState(
                    symbol: "square.stack",
                    title: visibleTracks.isEmpty ? "No albums yet" : "No matches",
                    message: visibleTracks.isEmpty ? "Import music and albums will be grouped here." : "Try a different album or artist name."
                )
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: HorizonSpacing.x3), GridItem(.flexible(), spacing: HorizonSpacing.x3)], spacing: HorizonSpacing.x4) {
                    ForEach(albumGroups) { group in
                        NavigationLink {
                            TrackCollectionView(
                                title: group.title,
                                subtitle: "\(group.artist)\(group.year.map { " · \($0)" } ?? "") · \(group.trackCount) track(s)",
                                filter: .album(group.title, group.artist)
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                                ArtworkView(key: group.artworkKey, size: 160, cornerRadius: HorizonRadius.medium)
                                    .aspectRatio(1, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                Text(group.title)
                                    .font(HorizonTypography.callout.font.weight(.semibold))
                                    .foregroundStyle(palette.textPrimary.color)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(group.artist)
                                    .font(HorizonTypography.caption.font)
                                    .foregroundStyle(palette.textSecondary.color)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func namedList<Destination: View>(_ groups: [NamedGroup], @ViewBuilder destination: @escaping (NamedGroup) -> Destination) -> some View {
        Group {
            if groups.isEmpty {
                HorizonEmptyState(
                    symbol: "person.2",
                    title: "Nothing to show",
                    message: "Import more music or clear the search."
                )
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { group in
                        NavigationLink {
                            destination(group)
                        } label: {
                            HStack(spacing: HorizonSpacing.x3) {
                                ArtworkView(key: group.artworkKey, size: 48, cornerRadius: HorizonRadius.small)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name)
                                        .font(HorizonTypography.body.font.weight(.medium))
                                        .foregroundStyle(palette.textPrimary.color)
                                        .lineLimit(1)
                                    Text("\(group.count) track\(group.count == 1 ? "" : "s")")
                                        .font(HorizonTypography.footnote.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(palette.textTertiary.color)
                            }
                            .padding(.vertical, HorizonSpacing.x2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline).padding(.leading, 60)
                    }
                }
            }
        }
    }
}

struct FolderBrowserView: View {
    let path: String
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var player: AudioPlayerService
    @Environment(\.horizonPalette) private var palette
    @Query(sort: \Track.title) private var allTracks: [Track]

    private var childFolders: [String] {
        var result = Set<String>()
        let baseComponents = path.isEmpty ? [] : path.split(separator: "/").map(String.init)
        for track in allTracks where !track.isHidden {
            let components = track.folderPath.split(separator: "/").map(String.init)
            guard components.count > baseComponents.count,
                  Array(components.prefix(baseComponents.count)) == baseComponents else { continue }
            let child = Array(components.prefix(baseComponents.count + 1))
            result.insert(child.joined(separator: "/"))
        }
        return result.sorted { TextNormalizer.sortTitle($0) < TextNormalizer.sortTitle($1) }
    }

    private var directTracks: [Track] {
        allTracks.filter { !$0.isHidden && $0.folderPath == path }
    }

    private var recursiveTracks: [Track] {
        allTracks.filter { track in
            guard !track.isHidden else { return false }
            if path.isEmpty { return true }
            return track.folderPath == path || track.folderPath.hasPrefix(path + "/")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            if !path.isEmpty {
                HStack(spacing: HorizonSpacing.x2) {
                    Button {
                        playRecursive(shuffled: false)
                    } label: {
                        Label("Play Folder", systemImage: "play.fill")
                    }
                    .buttonStyle(HorizonPrimaryButtonStyle())

                    Button {
                        playRecursive(shuffled: true)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                    .buttonStyle(HorizonPrimaryButtonStyle())
                }
            }

            if childFolders.isEmpty && directTracks.isEmpty {
                HorizonEmptyState(symbol: "folder", title: "No folders", message: "Folder structure from imported folders appears here.")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(childFolders, id: \.self) { folderPath in
                        NavigationLink {
                            FolderBrowserView(path: folderPath)
                        } label: {
                            HStack(spacing: HorizonSpacing.x3) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(palette.accentText.color)
                                    .frame(width: 48, height: 48)
                                    .background(RoundedRectangle(cornerRadius: HorizonRadius.small, style: .continuous).fill(palette.surface.color))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(folderPath.split(separator: "/").last.map(String.init) ?? folderPath)
                                        .font(HorizonTypography.body.font.weight(.medium))
                                        .foregroundStyle(palette.textPrimary.color)
                                    Text("\(recursiveCount(for: folderPath)) track(s)")
                                        .font(HorizonTypography.footnote.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(palette.textTertiary.color)
                            }
                            .padding(.vertical, HorizonSpacing.x2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline).padding(.leading, 60)
                    }

                    ForEach(directTracks) { track in
                        VStack(spacing: 0) {
                            TrackRow(track: track, showPlayCount: false, showDuration: true, showFormatBadge: true)
                            Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline).padding(.leading, 60)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard let playable = library.playableTrack(for: track) else { return }
                            let playables = recursiveTracks.compactMap { library.playableTrack(for: $0) }
                            guard let index = playables.firstIndex(where: { $0.id == playable.id }) else { return }
                            player.play(tracks: playables, startingAt: index)
                        }
                    }
                }
            }
        }
    }

    private func recursiveCount(for folder: String) -> Int {
        allTracks.filter { !$0.isHidden && ($0.folderPath == folder || $0.folderPath.hasPrefix(folder + "/")) }.count
    }

    private func playRecursive(shuffled: Bool) {
        let playables = recursiveTracks.compactMap { library.playableTrack(for: $0) }
        guard !playables.isEmpty else { return }
        if shuffled != player.isShuffled { player.toggleShuffle() }
        let index = shuffled ? Int.random(in: 0..<playables.count) : 0
        player.play(tracks: playables, startingAt: index)
    }
}
