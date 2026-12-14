import SwiftData
import SwiftUI
import UIKit

struct NowPlayingView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var lyrics: LyricsService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var trackModel: Track?
    @State private var waveformPeaks: [Float] = []
    @State private var showLyrics = false
    @State private var showVisualizer = false
    @State private var showTranslation = false

    @State private var showQueue = false
    @State private var showBookmarks = false
    @State private var showSleepTimer = false
    @State private var showSpeedPitch = false
    @State private var showSignalPath = false
    @State private var showEQ = false
    @State private var showAddPlaylist = false
    @State private var showEditTrack = false
    @State private var showEditLyrics = false
    @State private var showTapToSync = false
    @State private var showLyricSearch = false
    @State private var showLyricCard = false
    @State private var showOffsetSheet = false
    @State private var shareItems: [Any]?
    @State private var reloadToken = 0
    @State private var dragOffset: CGFloat = 0
    @State private var artworkDragX: CGFloat = 0
    @State private var message: String?

    private var taskKey: String {
        "\(player.currentTrack?.id.uuidString ?? "none")-\(reloadToken)"
    }

    var body: some View {
        GeometryReader { proxy in
            let isLandscape = proxy.size.width > proxy.size.height * 1.12
            ZStack {
                backgroundLayer
                VStack(spacing: 0) {
                    topBar
                    if isLandscape {
                        landscapeContent(proxy: proxy)
                    } else {
                        portraitContent(proxy: proxy)
                    }
                }
                .offset(y: max(0, dragOffset))
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .task(id: taskKey) {
            await refreshTrackData()
        }
        .onAppear {
            if settings.keepScreenAwake {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: settings.keepScreenAwake) { _, keepAwake in
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
        .onChange(of: showEditTrack) { _, shown in
            if !shown, let id = player.currentTrack?.id { trackModel = library.fetchTrack(id: id) }
        }
        .sheet(isPresented: $showQueue) {
            QueueView()
                .environmentObject(player)
                .environmentObject(library)
                .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showBookmarks) {
            BookmarksView(trackID: player.currentTrack?.id)
                .environmentObject(player)
                .environmentObject(library)
                .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerView()
                .environmentObject(player)
                .environmentObject(settings)
                .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showSpeedPitch) {
            SpeedPitchView()
                .environmentObject(settings)
                .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showSignalPath) {
            SignalPathView()
                .environmentObject(player)
                .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showEQ) {
            NavigationStack {
                EQView()
            }
            .environmentObject(settings)
            .environmentObject(library)
            .environment(\.horizonPalette, palette)
        }
        .sheet(isPresented: $showAddPlaylist) {
            if let id = player.currentTrack?.id {
                AddToPlaylistSheet(trackIDs: [id])
                    .environmentObject(library)
                    .environment(\.horizonPalette, palette)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showEditTrack) {
            if let trackModel {
                EditTrackView(track: trackModel)
                    .environmentObject(library)
                    .environment(\.horizonPalette, palette)
            }
        }
        .sheet(isPresented: $showEditLyrics) {
            if let id = player.currentTrack?.id {
                EditLyricsView(trackID: id, onSave: { reloadToken += 1 })
                    .environmentObject(library)
                    .environment(\.horizonPalette, palette)
            }
        }
        .sheet(isPresented: $showTapToSync) {
            if let track = player.currentTrack {
                TapToSyncView(track: track, initialLines: plainLyricLines, onSave: { reloadToken += 1 })
                    .environmentObject(player)
                    .environmentObject(library)
                    .environment(\.horizonPalette, palette)
            }
        }
        .sheet(isPresented: $showLyricSearch) {
            if let track = player.currentTrack {
                LyricSearchView(track: track)
                    .environmentObject(lyrics)
                    .environment(\.horizonPalette, palette)
            }
        }
        .sheet(isPresented: $showLyricCard) {
            if let document = lyrics.document, let track = player.currentTrack {
                LyricCardSheet(document: document, title: track.title, artist: track.artist)
                    .environment(\.horizonPalette, palette)
            }
        }
        .sheet(isPresented: $showOffsetSheet) {
            LyricsOffsetSheet(trackID: player.currentTrack?.id, onSave: {
                if let id = player.currentTrack?.id { trackModel = library.fetchTrack(id: id) }
                reloadToken += 1
            })
            .environmentObject(library)
            .environment(\.horizonPalette, palette)
            .presentationDetents([.height(260)])
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(items: shareItems).presentationDetents([.medium, .large])
            }
        }
        .alert("Lyrics", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var backgroundLayer: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            if let track = player.currentTrack,
               let image = ArtworkCache.shared.image(for: track.artworkKey) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .blur(radius: 90)
                    .opacity(0.16)
                    .ignoresSafeArea()
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: HorizonSpacing.x2) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(palette.textPrimary.color)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Now Playing")

            Spacer()
            Text("NOW PLAYING")
                .font(HorizonTypography.sectionLabel.font)
                .tracking(1.0)
                .foregroundStyle(palette.textSecondary.color)
            Spacer()

            AirPlayRoutePicker(tint: UIColor(palette.textPrimary.color))
                .frame(width: 40, height: 40)
                .accessibilityLabel("AirPlay")

            Button {
                showQueue = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Queue")
                        .font(HorizonTypography.caption.font.weight(.semibold))
                }
                .foregroundStyle(palette.textPrimary.color)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Capsule().fill(palette.surface.color))
                .overlay(Capsule().strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, HorizonSpacing.x4)
        .padding(.top, HorizonSpacing.x2)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 18)
                .onChanged { value in
                    if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                        dragOffset = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height > 110 {
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            dragOffset = 0
                        }
                    }
                }
        )
    }

    private func portraitContent(proxy: GeometryProxy) -> some View {
        let artSize = min(proxy.size.width - 72, 330)
        return VStack(spacing: 0) {
            centerContent(artSize: artSize)
                .frame(maxWidth: .infinity)
                .padding(.top, HorizonSpacing.x2)
            infoAndControls
        }
    }

    private func landscapeContent(proxy: GeometryProxy) -> some View {
        let artSize = min(proxy.size.height * 0.42, min(proxy.size.width * 0.36, 290))
        return HStack(spacing: HorizonSpacing.x6) {
            VStack(spacing: HorizonSpacing.x2) {
                centerContent(artSize: artSize)
                landscapeControls
            }
            .frame(maxWidth: proxy.size.width * 0.44)
            ScrollView {
                VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                    if let track = player.currentTrack {
                        Text(track.title)
                            .font(HorizonTypography.headline.font)
                            .foregroundStyle(palette.textPrimary.color)
                        Text("\(track.artist) — \(track.album)")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textSecondary.color)
                    }
                    lyricsPanel
                }
                .padding(.horizontal, HorizonSpacing.x2)
                .padding(.bottom, HorizonSpacing.x8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, HorizonSpacing.x6)
        .padding(.top, HorizonSpacing.x2)
    }

    private func centerContent(artSize: CGFloat) -> some View {
        ZStack {
            if showLyrics {
                lyricsPanel
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 300, maxHeight: 400)
            } else {
                artwork(artSize: artSize)
            }
            if showVisualizer {
                SpectrumVisualizerView()
                    .frame(maxWidth: min(artSize, 300))
                    .padding(.horizontal, HorizonSpacing.x4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            moreMenu
                .padding(.trailing, HorizonSpacing.x4)
                .padding(.top, HorizonSpacing.x1)
        }
    }

    private func artwork(artSize: CGFloat) -> some View {
        ArtworkView(key: player.currentTrack?.artworkKey, size: artSize, cornerRadius: HorizonRadius.extraLarge)
            .shadow(color: Color.black.opacity(0.22), radius: 22, x: 0, y: 12)
            .offset(x: artworkDragX)
            .rotationEffect(.degrees(Double(artworkDragX / max(artSize, 1)) * 3))
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        if abs(value.translation.width) >= abs(value.translation.height) {
                            artworkDragX = value.translation.width
                        }
                    }
                    .onEnded { value in
                        if value.translation.width < -60 {
                            player.next()
                        } else if value.translation.width > 60 {
                            player.previous()
                        }
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                            artworkDragX = 0
                        }
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                    showVisualizer.toggle()
                }
            }
            .accessibilityLabel("Album artwork. Swipe left or right to change track.")
    }

    private var lyricsPanel: some View {
        LyricsPanelView(
            document: lyrics.document,
            sourceLabel: lyrics.sourceLabel,
            translation: trackModel?.lyricsTranslation,
            isLoading: lyrics.isLoading,
            errorMessage: lyrics.errorMessage,
            currentTime: player.currentTime,
            offset: trackModel?.lyricsOffset ?? 0,
            fontSize: settings.lyricsFontSize,
            showTranslation: showTranslation,
            onSeek: { time in player.seek(to: time) }
        )
    }

    private var moreMenu: some View {
        Menu {
            moreMenuItems
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.textPrimary.color)
                .frame(width: 38, height: 38)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(Circle().strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
        }
        .accessibilityLabel("Lyrics and track options")
    }

    @ViewBuilder
    private var moreMenuItems: some View {
        if let track = player.currentTrack {
            Button {
                showAddPlaylist = true
            } label: { Label("Add to Playlist", systemImage: "text.badge.plus") }
            Button {
                showEditTrack = true
            } label: { Label("Edit Metadata", systemImage: "pencil") }
            if let trackModel {
                Button {
                    library.toggleFavorite(trackModel)
                } label: { Label(trackModel.isFavorite ? "Remove Favorite" : "Favorite", systemImage: "heart") }
            }
        }
        Button {
            showBookmarks = true
        } label: { Label("Bookmarks", systemImage: "bookmark") }
        Menu {
            Button("Set A at \(HorizonFormat.duration(player.currentTime))") { player.setLoopA() }
            Button("Set B at \(HorizonFormat.duration(player.currentTime))") { player.setLoopB() }
            if player.loopActive {
                Button("Clear A-B Loop") { player.clearLoop() }
            }
        } label: {
            Label(player.loopActive ? "A-B Loop active" : "A-B Loop", systemImage: "repeat.1.circle")
        }
        Button {
            showSleepTimer = true
        } label: { Label(player.hasActiveSleepTimer ? "Sleep Timer active" : "Sleep Timer", systemImage: "moon.zzz") }
        Button {
            showSpeedPitch = true
        } label: { Label("Speed & Pitch", systemImage: "speedometer") }
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                showVisualizer.toggle()
            }
        } label: { Label(showVisualizer ? "Hide Visualizer" : "Show Visualizer", systemImage: "waveform") }
        Divider()
        Button {
            showEditLyrics = true
        } label: { Label("Edit Lyrics", systemImage: "square.and.pencil") }
        Button {
            showTapToSync = true
        } label: { Label("Tap-to-Sync Timing", systemImage: "hand.tap") }
        Button {
            showLyricSearch = true
        } label: { Label("Search Online / Choose Version", systemImage: "magnifyingglass") }
        Button {
            settings.autoSearchLyrics.toggle()
        } label: { Label(settings.autoSearchLyrics ? "Turn Off Auto Search" : "Search Automatically", systemImage: "checkmark.circle") }
        Button {
            showOffsetSheet = true
        } label: { Label("Adjust Timing", systemImage: "timer") }
        if trackModel?.lyricsTranslation?.isEmpty == false {
            Button {
                showTranslation.toggle()
            } label: { Label(showTranslation ? "Hide Translation" : "Show Translation", systemImage: "character.book.closed") }
        }
        Button {
            exportLRC()
        } label: { Label("Export .lrc", systemImage: "square.and.arrow.up") }
        Button {
            showLyricCard = true
        } label: { Label("Share Lyric Card", systemImage: "photo.on.rectangle") }
        Button(role: .destructive) {
            removeLyrics()
        } label: { Label("Remove Lyrics", systemImage: "trash") }
        Divider()
        if let track = player.currentTrack {
            Button {
                showSignalPath = true
            } label: { Label("Signal Path", systemImage: "point.3.connected.trianglepath.dotted") }
            ShareLink(item: track.url) {
                Label("Share Audio File", systemImage: "square.and.arrow.up")
            }
        }
    }

    private var infoAndControls: some View {
        VStack(spacing: 0) {
            infoSection
            playerControls
            bottomPill
        }
        .padding(.horizontal, HorizonSpacing.x4)
        .padding(.bottom, HorizonSpacing.x2)
    }

    private var landscapeControls: some View {
        VStack(spacing: HorizonSpacing.x2) {
            infoSection
            playerControls
            bottomPill
        }
    }

    private var infoSection: some View {
        VStack(spacing: HorizonSpacing.x2) {
            if let track = player.currentTrack {
                VStack(spacing: 3) {
                    Text(track.title)
                        .font(HorizonTypography.headline.font)
                        .foregroundStyle(palette.textPrimary.color)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text("\(track.artist) — \(track.album)")
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textSecondary.color)
                        .lineLimit(1)
                }
                .padding(.top, HorizonSpacing.x2)

                Button {
                    showSignalPath = true
                } label: {
                    HStack(spacing: 5) {
                        Text(track.formatBadge)
                            .font(HorizonTypography.caption.font.monospacedDigit())
                        Image(systemName: "info.circle")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(palette.textSecondary.color)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.surface.color))
                    .overlay(Capsule().strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show signal path")

                HStack(spacing: HorizonSpacing.x4) {
                    Button {
                        if let model = library.fetchTrack(id: track.id) {
                            library.toggleFavorite(model)
                            trackModel = model
                        }
                    } label: {
                        Image(systemName: trackModel?.isFavorite == true ? "heart.fill" : "heart")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(trackModel?.isFavorite == true ? palette.accentText.color : palette.textSecondary.color)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Favorite")

                    StarRatingView(rating: trackModel?.rating ?? 0, onSelect: { newRating in
                        if let model = trackModel {
                            library.setRating(newRating, for: model)
                            trackModel?.rating = newRating
                        }
                    }, size: 15)
                }

                WaveformScrubber(
                    peaks: waveformPeaks,
                    duration: player.duration > 0 ? player.duration : track.duration,
                    currentTime: player.currentTime,
                    loopA: player.loopA,
                    loopB: player.loopB,
                    onSeek: { time in player.seek(to: time) }
                )
                .padding(.top, HorizonSpacing.x1)

                HStack {
                    Text(HorizonFormat.duration(player.currentTime))
                        .font(HorizonTypography.caption.font.monospacedDigit())
                        .foregroundStyle(palette.textSecondary.color)
                    Spacer()
                    Text("-\(HorizonFormat.duration(max(0, (player.duration > 0 ? player.duration : track.duration) - player.currentTime)))")
                        .font(HorizonTypography.caption.font.monospacedDigit())
                        .foregroundStyle(palette.textSecondary.color)
                }

                SystemVolumeSlider(tint: UIColor(palette.textTertiary.color))
                    .frame(height: 26)
            } else {
                Text("Nothing playing")
                    .font(HorizonTypography.title.font)
                    .foregroundStyle(palette.textSecondary.color)
                    .padding(.vertical, HorizonSpacing.x12)
            }
        }
    }

    private var playerControls: some View {
        HStack(spacing: HorizonSpacing.x4) {
            Button {
                player.skip(by: -settings.skipInterval)
            } label: {
                Image(systemName: "gobackward.\(Int(settings.skipInterval))")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.textPrimary.color)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip backward \(Int(settings.skipInterval)) seconds")

            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(palette.textPrimary.color)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous track")

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(palette.onAccent.color)
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(palette.accentFill.color))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(palette.textPrimary.color)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next track")

            Button {
                player.skip(by: settings.skipInterval)
            } label: {
                Image(systemName: "goforward.\(Int(settings.skipInterval))")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.textPrimary.color)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip forward \(Int(settings.skipInterval)) seconds")
        }
        .padding(.vertical, HorizonSpacing.x2)
    }

    private var bottomPill: some View {
        HStack(spacing: 0) {
            pillButton(symbol: player.repeatSymbol, label: "Repeat \(player.repeatMode.title)", active: player.repeatActive) {
                player.toggleRepeatMode()
            }
            pillButton(symbol: "shuffle", label: player.isShuffled ? "Shuffle on" : "Shuffle off", active: player.isShuffled) {
                player.toggleShuffle()
            }
            pillButton(symbol: "quote.bubble", label: showLyrics ? "Hide lyrics" : "Show lyrics", active: showLyrics) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    showLyrics.toggle()
                }
            }
            pillButton(symbol: "slider.vertical.3", label: "Equalizer", active: settings.eqEnabled) {
                showEQ = true
            }
            Menu {
                moreMenuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.textSecondary.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More options")
        }
        .padding(.horizontal, HorizonSpacing.x3)
        .frame(height: 54)
        .background(Capsule(style: .continuous).fill(.ultraThinMaterial))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private func pillButton(symbol: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(active ? palette.accentText.color : palette.textSecondary.color)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var plainLyricLines: [String] {
        if let document = lyrics.document {
            if !document.lines.isEmpty {
                return document.lines.map(\.text)
            }
            return document.rawText.components(separatedBy: .newlines)
        }
        return (trackModel?.customLyrics ?? trackModel?.embeddedLyrics ?? trackModel?.sidecarLyrics ?? "").components(separatedBy: .newlines)
    }

    private func refreshTrackData() async {
        guard let track = player.currentTrack else {
            trackModel = nil
            waveformPeaks = []
            lyrics.reset()
            return
        }
        let model = library.fetchTrack(id: track.id)
        trackModel = model
        waveformPeaks = await WaveformStore.shared.peaks(for: track)
        await lyrics.load(
            track: track,
            customLyrics: model?.customLyrics,
            embeddedLyrics: model?.embeddedLyrics,
            sidecarLyrics: model?.sidecarLyrics,
            offset: model?.lyricsOffset ?? 0,
            allowOnline: settings.autoSearchLyrics
        )
    }

    private func exportLRC() {
        let offset = trackModel?.lyricsOffset ?? 0
        let text: String
        if let document = lyrics.document {
            text = LRCExporter.export(document, offset: offset)
        } else {
            text = ""
        }
        guard !text.isEmpty else {
            message = "No lyrics to export."
            return
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonLyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = (player.currentTrack?.title ?? "lyrics").replacingOccurrences(of: "/", with: "-")
        let url = directory.appendingPathComponent("\(filename).lrc")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            shareItems = [url]
        } catch {
            message = "Could not export lyrics."
        }
    }

    private func removeLyrics() {
        guard let model = trackModel else { return }
        model.customLyrics = nil
        model.embeddedLyrics = nil
        model.sidecarLyrics = nil
        model.lyricsTranslation = nil
        model.lyricsSource = nil
        if let id = player.currentTrack?.id {
            lyrics.removeCachedLyrics(trackID: id)
        }
        try? library.context.save()
        reloadToken += 1
    }
}

struct LyricsOffsetSheet: View {
    let trackID: UUID?
    let onSave: () -> Void
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var offset: Double = 0

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            VStack(spacing: HorizonSpacing.x4) {
                Text("Adjust Timing")
                    .font(HorizonTypography.headline.font)
                    .foregroundStyle(palette.textPrimary.color)
                Text(String(format: "%+.1f seconds", offset))
                    .font(HorizonTypography.title.font.monospacedDigit())
                    .foregroundStyle(palette.accentText.color)
                Slider(value: $offset, in: -10...10, step: 0.1)
                    .tint(palette.accentText.color)
                Text("Positive values show lyrics earlier in the track. Saved per track without editing the lyric file.")
                    .font(HorizonTypography.footnote.font)
                    .foregroundStyle(palette.textSecondary.color)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                Button("Save Offset") {
                    if let trackID, let track = library.fetchTrack(id: trackID) {
                        track.lyricsOffset = offset
                        try? library.context.save()
                    }
                    onSave()
                    dismiss()
                }
                .buttonStyle(HorizonPrimaryButtonStyle())
            }
            .padding(HorizonSpacing.x6)
        }
        .onAppear {
            if let trackID, let track = library.fetchTrack(id: trackID) {
                offset = track.lyricsOffset
            }
        }
    }
}

