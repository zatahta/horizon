import SwiftData
import SwiftUI

struct LyricsPanelView: View {
    let document: LyricsDocument?
    let sourceLabel: String
    let translation: String?
    let isLoading: Bool
    let errorMessage: String?
    let currentTime: TimeInterval
    let offset: TimeInterval
    let fontSize: Double
    let showTranslation: Bool
    let onSeek: (TimeInterval) -> Void

    @Environment(\.horizonPalette) private var palette

    private var adjustedDocument: LyricsDocument? {
        guard let document else { return nil }
        let shifted = document.applying(offset: offset)
        return showTranslation ? shifted.appending(translation: translation) : shifted
    }

    var body: some View {
        Group {
            if isLoading {
                VStack(spacing: HorizonSpacing.x3) {
                    ProgressView().tint(palette.accentText.color)
                    Text("Looking up lyrics…")
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textSecondary.color)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let adjustedDocument, adjustedDocument.isSynced {
                SyncedLyricsView(
                    document: adjustedDocument,
                    currentTime: currentTime,
                    fontSize: fontSize,
                    onSeek: onSeek
                )
            } else if let adjustedDocument, !adjustedDocument.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ScrollView {
                    Text(adjustedDocument.plainText)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundStyle(palette.textPrimary.color)
                        .lineSpacing(fontSize * 0.35)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, HorizonSpacing.x6)
                        .padding(.vertical, HorizonSpacing.x4)
                }
            } else {
                VStack(spacing: HorizonSpacing.x3) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 30, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(palette.textTertiary.color)
                    Text("No lyrics for this track")
                        .font(HorizonTypography.headline.font)
                        .foregroundStyle(palette.textPrimary.color)
                    Text(errorMessage ?? "Open the … menu to edit lyrics, tap-to-sync, or search LRCLIB.")
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textSecondary.color)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, HorizonSpacing.x8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .overlay(alignment: .topLeading) {
            if !sourceLabel.isEmpty && !isLoading {
                Text(sourceLabel.uppercased())
                    .font(HorizonTypography.sectionLabel.font)
                    .tracking(0.7)
                    .foregroundStyle(palette.textTertiary.color)
                    .padding(.horizontal, HorizonSpacing.x6)
                    .padding(.top, HorizonSpacing.x2)
            }
        }
    }
}

struct SyncedLyricsView: View {
    let document: LyricsDocument
    let currentTime: TimeInterval
    let fontSize: Double
    let onSeek: (TimeInterval) -> Void

    @Environment(\.horizonPalette) private var palette
    @State private var autoScrollPaused = false
    @State private var lastActiveIndex: Int?

    private var activeIndex: Int? {
        document.activeLineIndex(at: currentTime)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: fontSize * 0.9) {
                        ForEach(Array(document.lines.enumerated()), id: \.element.id) { index, line in
                            Button {
                                onSeek(max(0, line.time))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    lineText(line, isActive: index == activeIndex)
                                    if let translation = line.translation {
                                        Text(translation)
                                            .font(.system(size: max(13, fontSize * 0.62), weight: .regular))
                                            .foregroundStyle(palette.textSecondary.color)
                                            .lineSpacing(4)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(index)
                        }
                    }
                    .padding(.top, HorizonSpacing.x8)
                    .padding(.bottom, HorizonSpacing.x16)
                    .padding(.horizontal, HorizonSpacing.x6)
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { _ in
                            autoScrollPaused = true
                        }
                )

                if autoScrollPaused {
                    Button {
                        autoScrollPaused = false
                        if let activeIndex {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(activeIndex, anchor: .center)
                            }
                        }
                    } label: {
                        HStack(spacing: HorizonSpacing.x1) {
                            Image(systemName: "arrow.down.to.line.compact")
                            Text("Resync")
                        }
                        .font(HorizonTypography.footnote.font.weight(.semibold))
                        .foregroundStyle(palette.onAccent.color)
                        .padding(.horizontal, HorizonSpacing.x3)
                        .frame(height: 34)
                        .background(Capsule().fill(palette.accentFill.color))
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, HorizonSpacing.x4)
                    .padding(.bottom, HorizonSpacing.x3)
                }
            }
            .onAppear {
                if let activeIndex {
                    proxy.scrollTo(activeIndex, anchor: .center)
                }
                lastActiveIndex = activeIndex
            }
            .onChange(of: activeIndex) { _, newValue in
                guard newValue != lastActiveIndex else { return }
                lastActiveIndex = newValue
                guard !autoScrollPaused, let newValue else { return }
                withAnimation(.easeInOut(duration: 0.28)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
    }

    private func lineText(_ line: LyricLine, isActive: Bool) -> some View {
        let baseColor = isActive ? palette.textPrimary.color : palette.textSecondary.color
        let progressColor = isActive ? palette.accentText.color : palette.textTertiary.color

        return Group {
            if line.words.isEmpty {
                Text(line.text)
                    .font(.system(size: fontSize, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? palette.textPrimary.color : palette.textSecondary.color)
                    .lineSpacing(fontSize * 0.22)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            } else {
                Text(attributedWords(line: line, progressColor: progressColor, baseColor: baseColor))
                    .font(.system(size: fontSize, weight: isActive ? .semibold : .medium))
                    .lineSpacing(fontSize * 0.22)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private func attributedWords(line: LyricLine, progressColor: Color, baseColor: Color) -> AttributedString {
        var result = AttributedString()
        for (index, word) in line.words.enumerated() {
            var part = AttributedString(word.text)
            let sung = currentTime >= word.time
            let isCurrent = currentTime >= word.time && (index + 1 >= line.words.count || currentTime < line.words[index + 1].time)
            part.foregroundColor = isCurrent ? progressColor : (sung ? baseColor : palette.textTertiary.color)
            result.append(part)
        }
        return result
    }
}

struct EditLyricsView: View {
    let trackID: UUID
    let onSave: () -> Void
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var lyricsText = ""
    @State private var translationText = ""

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            Text("Lyrics (plain text or LRC)")
                                .font(HorizonTypography.headline.font)
                                .foregroundStyle(palette.textPrimary.color)
                            TextEditor(text: $lyricsText)
                                .font(.system(size: 15, weight: .regular, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(HorizonSpacing.x2)
                                .frame(minHeight: 220)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                        }
                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            Text("Translation (optional, plain lines or LRC)")
                                .font(HorizonTypography.headline.font)
                                .foregroundStyle(palette.textPrimary.color)
                            TextEditor(text: $translationText)
                                .font(.system(size: 15, weight: .regular, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(HorizonSpacing.x2)
                                .frame(minHeight: 140)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                        }
                        Text("LRC uses [mm:ss.xx] line timestamps. Enhanced LRC word timestamps like <mm:ss.xx> are supported. Tap-to-Sync creates standard LRC for you.")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textTertiary.color)
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Edit Lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }.fontWeight(.semibold)
                }
            }
            .onAppear {
                guard let track = library.fetchTrack(id: trackID) else { return }
                lyricsText = track.customLyrics ?? track.embeddedLyrics ?? track.sidecarLyrics ?? ""
                translationText = track.lyricsTranslation ?? ""
            }
        }
    }

    private func save() {
        guard let track = library.fetchTrack(id: trackID) else { dismiss(); return }
        let cleaned = lyricsText.trimmingCharacters(in: .whitespacesAndNewlines)
        track.customLyrics = cleaned.isEmpty ? nil : lyricsText
        if !cleaned.isEmpty { track.lyricsSource = "Manual" }
        let cleanedTranslation = translationText.trimmingCharacters(in: .whitespacesAndNewlines)
        track.lyricsTranslation = cleanedTranslation.isEmpty ? nil : translationText
        try? library.context.save()
        onSave()
        dismiss()
    }
}

struct TapToSyncView: View {
    let track: PlayableTrack
    let initialLines: [String]
    let onSave: () -> Void

    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [String] = []
    @State private var stamps: [TimeInterval?] = []
    @State private var currentIndex = 0
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                VStack(spacing: HorizonSpacing.x4) {
                    VStack(spacing: HorizonSpacing.x1) {
                        Text(HorizonFormat.preciseDuration(player.currentTime))
                            .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.textPrimary.color)
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Label(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(HorizonTypography.callout.font.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentText.color)
                    }
                    .padding(.top, HorizonSpacing.x4)

                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                                ForEach(lines.indices, id: \.self) { index in
                                    HStack(alignment: .top, spacing: HorizonSpacing.x3) {
                                        Text(stamps.indices.contains(index) && stamps[index] != nil ? HorizonFormat.preciseDuration(stamps[index] ?? 0) : "—")
                                            .font(HorizonTypography.caption.font.monospacedDigit())
                                            .foregroundStyle(palette.textTertiary.color)
                                            .frame(width: 58, alignment: .leading)
                                        Text(lines[index])
                                            .font(.system(size: 18, weight: index == currentIndex ? .semibold : .regular))
                                            .foregroundStyle(index == currentIndex ? palette.textPrimary.color : palette.textSecondary.color.opacity(index < currentIndex ? 0.55 : 1))
                                            .lineSpacing(4)
                                    }
                                    .padding(.horizontal, HorizonSpacing.x4)
                                    .id(index)
                                }
                            }
                            .padding(.vertical, HorizonSpacing.x2)
                        }
                        .onChange(of: currentIndex) { _, newValue in
                            withAnimation { proxy.scrollTo(newValue, anchor: .center) }
                        }
                    }

                    if let message {
                        Text(message)
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.destructive.color)
                    }

                    VStack(spacing: HorizonSpacing.x2) {
                        Button {
                            stampCurrentLine()
                        } label: {
                            Label(currentIndex < lines.count ? "Stamp Line at \(HorizonFormat.preciseDuration(player.currentTime))" : "All Lines Stamped", systemImage: "hand.tap")
                        }
                        .buttonStyle(HorizonPrimaryButtonStyle())
                        .disabled(currentIndex >= lines.count || lines.isEmpty)

                        HStack(spacing: HorizonSpacing.x2) {
                            HorizonSecondaryButton("Undo Last", systemImage: "arrow.uturn.backward") {
                                guard currentIndex > 0 else { return }
                                currentIndex -= 1
                                if stamps.indices.contains(currentIndex) { stamps[currentIndex] = nil }
                            }
                            HorizonSecondaryButton("Restart", systemImage: "backward.end") {
                                currentIndex = 0
                                stamps = Array(repeating: nil, count: lines.count)
                                player.seek(to: 0)
                            }
                        }
                    }
                    .padding(.horizontal, HorizonSpacing.x4)
                    .padding(.bottom, HorizonSpacing.x4)
                }
            }
            .navigationTitle("Tap to Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }.fontWeight(.semibold)
                }
            }
            .onAppear {
                lines = initialLines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                stamps = Array(repeating: nil, count: lines.count)
            }
        }
    }

    private func stampCurrentLine() {
        guard lines.indices.contains(currentIndex) else { return }
        if currentIndex > 0, stamps.indices.contains(currentIndex - 1),
           let previous = stamps[currentIndex - 1], player.currentTime < previous {
            message = "Stamp times must increase. Restart or undo."
            return
        }
        if stamps.indices.contains(currentIndex) { stamps[currentIndex] = player.currentTime }
        currentIndex += 1
        message = nil
    }

    private func save() {
        let indexed = lines.enumerated().compactMap { index, text -> String? in
            guard stamps.indices.contains(index), let time = stamps[index] else { return nil }
            let minutes = Int(max(0, time)) / 60
            let seconds = max(0, time).truncatingRemainder(dividingBy: 60)
            return String(format: "[%02d:%05.2f]%@", minutes, seconds, text)
        }
        guard !indexed.isEmpty else {
            message = "Stamp at least one line before saving."
            return
        }
        if let model = library.fetchTrack(id: track.id) {
            model.customLyrics = indexed.joined(separator: "\n")
            model.lyricsSource = "Tap-to-Sync"
            try? library.context.save()
        }
        onSave()
        dismiss()
    }
}

struct LyricSearchView: View {
    let track: PlayableTrack
    @EnvironmentObject private var lyrics: LyricsService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var artist = ""
    @State private var album = ""
    @State private var didSearch = false

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                        VStack(spacing: HorizonSpacing.x2) {
                            TextField("Track title", text: $title)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, HorizonSpacing.x3)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                            TextField("Artist", text: $artist)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, HorizonSpacing.x3)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                            TextField("Album (optional)", text: $album)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, HorizonSpacing.x3)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                            Button {
                                Task {
                                    didSearch = true
                                    await lyrics.searchOnline(track: track, title: title, artist: artist, album: album, duration: track.duration)
                                }
                            } label: {
                                Label("Search LRCLIB", systemImage: "magnifyingglass")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            .disabled(lyrics.isLoading)
                        }
                        .padding(HorizonSpacing.x4)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        if lyrics.isLoading {
                            ProgressView("Searching LRCLIB…")
                                .tint(palette.accentText.color)
                                .frame(maxWidth: .infinity)
                                .padding()
                        } else if let error = lyrics.errorMessage, didSearch {
                            Text(error)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.destructive.color)
                        }

                        if !lyrics.searchResults.isEmpty {
                            HorizonSectionHeader(title: "Versions")
                            ForEach(lyrics.searchResults) { result in
                                VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                                    Text(result.trackName)
                                        .font(HorizonTypography.callout.font.weight(.semibold))
                                        .foregroundStyle(palette.textPrimary.color)
                                    Text("\(result.artistName) · \(result.albumName)")
                                        .font(HorizonTypography.footnote.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                    HStack(spacing: HorizonSpacing.x2) {
                                        if result.syncedLyrics?.isEmpty == false {
                                            badge("Synced", accent: true)
                                        } else {
                                            badge("Plain", accent: false)
                                        }
                                        if result.instrumental { badge("Instrumental", accent: false) }
                                        Text(HorizonFormat.duration(result.duration))
                                            .font(HorizonTypography.caption.font.monospacedDigit())
                                            .foregroundStyle(palette.textTertiary.color)
                                    }
                                    if result.bestText != nil {
                                        Button("Use This Version") {
                                            lyrics.apply(result: result, trackID: track.id)
                                            dismiss()
                                        }
                                        .font(HorizonTypography.footnote.font.weight(.semibold))
                                        .foregroundStyle(palette.accentText.color)
                                    }
                                }
                                .padding(HorizonSpacing.x3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                                .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                            }
                        }
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Search Lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } }
            }
            .onAppear {
                title = track.title
                artist = track.artist
                album = track.album
            }
        }
    }

    private func badge(_ text: String, accent: Bool) -> some View {
        Text(text)
            .font(HorizonTypography.sectionLabel.font)
            .tracking(0.5)
            .foregroundStyle(accent ? palette.accentText.color : palette.textSecondary.color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(accent ? palette.accentFill.color.opacity(0.14) : palette.elevatedSurface.color))
    }
}

struct LyricCardSheet: View {
    let document: LyricsDocument
    let title: String
    let artist: String
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @State private var selected = Set<Int>()
    @State private var themeIndex = 0
    @State private var shareItems: [Any]?

    private let themes: [(background: Color, text: Color, secondary: Color, accent: Color)] = [
        (Color(red: 0.065, green: 0.065, blue: 0.075), Color(red: 0.96, green: 0.96, blue: 0.97), Color(red: 0.63, green: 0.63, blue: 0.66), Color(red: 0.29, green: 0.87, blue: 0.52)),
        (Color(red: 0.96, green: 0.95, blue: 0.93), Color(red: 0.07, green: 0.07, blue: 0.08), Color(red: 0.38, green: 0.38, blue: 0.4), Color(red: 0.086, green: 0.4, blue: 0.2)),
        (Color.black, Color.white, Color(red: 0.6, green: 0.6, blue: 0.62), Color(red: 0.29, green: 0.87, blue: 0.52))
    ]

    private var selectableLines: [SelectableLyricLine] {
        if document.lines.isEmpty {
            return document.plainText.components(separatedBy: .newlines).enumerated().compactMap { index, line in
                line.trimmingCharacters(in: .whitespaces).isEmpty ? nil : SelectableLyricLine(id: index, text: line)
            }
        }
        return document.lines.enumerated().map { index, line in
            SelectableLyricLine(id: index, text: line.text)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        cardPreview
                            .frame(maxWidth: .infinity)

                        HStack(spacing: HorizonSpacing.x2) {
                            ForEach(themes.indices, id: \.self) { index in
                                Button {
                                    themeIndex = index
                                } label: {
                                    Circle()
                                        .fill(themes[index].background)
                                        .frame(width: 30, height: 30)
                                        .overlay(Circle().strokeBorder(themeIndex == index ? palette.accentText.color : palette.hairline.color, lineWidth: themeIndex == index ? 2 : 0.5))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Theme \(index + 1)")
                            }
                        }

                        Text("Select lines")
                            .font(HorizonTypography.headline.font)
                            .foregroundStyle(palette.textPrimary.color)
                        VStack(spacing: 0) {
                            ForEach(selectableLines) { item in
                                Button {
                                    if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
                                } label: {
                                    HStack(spacing: HorizonSpacing.x3) {
                                        Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(item.id) ? palette.accentText.color : palette.textTertiary.color)
                                        Text(item.text)
                                            .font(HorizonTypography.callout.font)
                                            .foregroundStyle(palette.textPrimary.color)
                                            .multilineTextAlignment(.leading)
                                            .lineLimit(2)
                                        Spacer()
                                    }
                                    .padding(.vertical, HorizonSpacing.x2)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline)
                            }
                        }
                        .padding(.horizontal, HorizonSpacing.x3)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Share Lyric Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share") { renderCard() }
                        .fontWeight(.semibold)
                        .disabled(selected.isEmpty)
                }
            }
            .onAppear {
                if selected.isEmpty {
                    for item in selectableLines.prefix(4) { selected.insert(item.id) }
                }
            }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                if let shareItems {
                    ShareSheet(items: shareItems).presentationDetents([.medium, .large])
                }
            }
        }
    }

    private var cardPreview: some View {
        cardContent
            .frame(width: 300, height: 400)
            .padding(24)
            .background(themes[themeIndex].background)
            .clipShape(RoundedRectangle(cornerRadius: HorizonRadius.extraLarge, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.extraLarge, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var cardContent: some View {
        let theme = themes[themeIndex]
        let lines = selectableLines.filter { selected.contains($0.id) }.sorted { $0.id < $1.id }
        return VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.text)
                .lineLimit(2)
            Text(artist)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
            Spacer(minLength: 2)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines) { item in
                    Text(item.text)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(theme.text)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 2)
            HStack {
                Text("HORIZON")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(theme.accent)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func renderCard() {
        let renderer = ImageRenderer(content: cardPreview)
        renderer.scale = displayScale
        guard let image = renderer.uiImage, let data = image.pngData() else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonLyricCards", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("horizon-lyric-card.png")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = [url]
        } catch {
            shareItems = nil
        }
    }
}


private struct SelectableLyricLine: Identifiable {
    let id: Int
    let text: String
}
