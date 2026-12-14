import SwiftData
import SwiftUI

struct WaveformScrubber: View {
    let peaks: [Float]
    let duration: Double
    let currentTime: TimeInterval
    let loopA: TimeInterval?
    let loopB: TimeInterval?
    let onSeek: (TimeInterval) -> Void

    @Environment(\.horizonPalette) private var palette
    @State private var dragStartFraction: Double?
    @State private var dragStartTime: TimeInterval = 0
    @State private var dragFraction: Double?

    private var displayFraction: Double {
        if let dragFraction { return dragFraction }
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    private var displayTime: TimeInterval {
        displayFraction * max(duration, 0)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let height = max(proxy.size.height, 1)
            ZStack(alignment: .topTrailing) {
                Canvas { context, size in
                    if peaks.isEmpty {
                        let rect = CGRect(x: 0, y: size.height / 2, width: size.width * displayFraction, height: 2)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(palette.accentFill.color))
                        let trackRect = CGRect(x: 0, y: size.height / 2 - 0.5, width: size.width, height: 1)
                        context.fill(Path(roundedRect: trackRect, cornerRadius: 0.5), with: .color(palette.hairline.color))
                    } else {
                        let count = peaks.count
                        let spacing: CGFloat = 1.5
                        let barWidth = max(1, (size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
                        for index in 0..<count {
                            let x = CGFloat(index) * (barWidth + spacing)
                            let peak = CGFloat(min(max(peaks[index], 0.04), 1))
                            let barHeight = max(3, peak * (size.height - 4))
                            let rect = CGRect(x: x, y: (size.height - barHeight) / 2, width: barWidth, height: barHeight)
                            let fraction = Double(index) / Double(max(count - 1, 1))
                            let played = fraction <= displayFraction
                            context.fill(
                                Path(roundedRect: rect, cornerRadius: barWidth / 2),
                                with: .color(played ? palette.accentFill.color : palette.textTertiary.color.opacity(0.45))
                            )
                        }
                    }
                    if let loopA, duration > 0 {
                        let x = size.width * CGFloat(min(max(loopA / duration, 0), 1))
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(path, with: .color(palette.accentText.color), lineWidth: 1)
                    }
                    if let loopB, duration > 0 {
                        let x = size.width * CGFloat(min(max(loopB / duration, 0), 1))
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(path, with: .color(palette.accentText.color), lineWidth: 1)
                    }
                    if dragFraction != nil {
                        let x = size.width * CGFloat(displayFraction)
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(path, with: .color(palette.textPrimary.color), lineWidth: 1.5)
                    }
                }
                if dragFraction != nil {
                    Text(HorizonFormat.duration(displayTime))
                        .font(HorizonTypography.caption.font.monospacedDigit())
                        .foregroundStyle(palette.textPrimary.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.ultraThinMaterial))
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStartFraction == nil {
                            dragStartFraction = duration > 0 ? min(max(currentTime / duration, 0), 1) : 0
                            dragStartTime = currentTime
                        }
                        let start = dragStartFraction ?? 0
                        let horizontal = Double(value.translation.width / width)
                        let fineVertical = Double(-value.translation.height / max(height, 1)) * 0.06
                        let fraction = min(max(start + horizontal + fineVertical, 0), 1)
                        dragFraction = fraction
                    }
                    .onEnded { _ in
                        if let dragFraction {
                            onSeek(dragFraction * max(duration, 0))
                        }
                        dragStartFraction = nil
                        dragFraction = nil
                    }
            )
        }
        .frame(height: 56)
        .accessibilityElement()
        .accessibilityLabel("Playback scrubber")
        .accessibilityValue(HorizonFormat.duration(displayTime))
        .accessibilityAdjustableAction { direction in
            let step = max(1, duration * 0.02)
            switch direction {
            case .increment: onSeek(min(currentTime + step, duration))
            case .decrement: onSeek(max(currentTime - step, 0))
            @unknown default: break
            }
        }
    }
}

struct SpectrumVisualizerView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
            HStack {
                Text("LIVE SPECTRUM")
                    .font(HorizonTypography.sectionLabel.font)
                    .tracking(0.8)
                    .foregroundStyle(palette.textSecondary.color)
                Spacer()
                Text("REAL FFT · 1024")
                    .font(HorizonTypography.caption.font.monospacedDigit())
                    .foregroundStyle(palette.textTertiary.color)
            }
            Canvas { context, size in
                let bands = player.spectrum
                guard !bands.isEmpty else { return }
                let count = bands.count
                let spacing: CGFloat = 3
                let barWidth = max(2, (size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
                for (index, value) in bands.enumerated() {
                    let height = max(3, CGFloat(value) * size.height)
                    let rect = CGRect(x: CGFloat(index) * (barWidth + spacing), y: size.height - height, width: barWidth, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(palette.accentFill.color.opacity(0.85)))
                }
            }
            .frame(height: 110)
            .padding(HorizonSpacing.x3)
            .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live audio spectrum visualizer")
    }
}

struct SignalPathView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(player.signalPathLines().enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.0.uppercased())
                                    .font(HorizonTypography.sectionLabel.font)
                                    .tracking(0.7)
                                    .foregroundStyle(palette.textTertiary.color)
                                Text(item.1)
                                    .font(HorizonTypography.callout.font)
                                    .foregroundStyle(palette.textPrimary.color)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, HorizonSpacing.x3)
                            if item.0 != player.signalPathLines().last?.0 {
                                Rectangle().fill(palette.hairline.color).frame(height: HorizonStroke.hairline)
                            }
                        }
                        Text("iOS routes audio through AVAudioEngine's Float32 graph. Hardware sample rate and bit depth depend on the active output route; apps cannot force bit-perfect output.")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textTertiary.color)
                            .padding(.top, HorizonSpacing.x4)
                    }
                    .padding(HorizonSpacing.x4)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                    .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Signal Path")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SpeedPitchView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            HStack {
                                Text("Playback Speed")
                                    .font(HorizonTypography.headline.font)
                                Spacer()
                                Text(String(format: "%.2fx", settings.playbackRate))
                                    .font(HorizonTypography.callout.font.monospacedDigit())
                                    .foregroundStyle(palette.textSecondary.color)
                            }
                            Slider(value: $settings.playbackRate, in: 0.5...2.0, step: 0.05)
                                .tint(palette.accentText.color)
                            Text("Speed changes use AVAudioUnitTimePitch with pitch preservation.")
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.textTertiary.color)
                        }
                        .padding(HorizonSpacing.x4)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            HStack {
                                Text("Pitch Shift")
                                    .font(HorizonTypography.headline.font)
                                Spacer()
                                Text(String(format: "%+.1f semitones", settings.pitchSemitones))
                                    .font(HorizonTypography.callout.font.monospacedDigit())
                                    .foregroundStyle(palette.textSecondary.color)
                            }
                            Slider(value: $settings.pitchSemitones, in: -12...12, step: 1)
                                .tint(palette.accentText.color)
                        }
                        .padding(HorizonSpacing.x4)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        HorizonSecondaryButton("Reset to Normal", systemImage: "arrow.counterclockwise") {
                            settings.playbackRate = 1.0
                            settings.pitchSemitones = 0
                        }
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Speed & Pitch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct SleepTimerView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Double = 30
    @State private var trackCount: Int = 1

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        if let end = player.sleepTimerEndDate {
                            activeCard("Stops at \(HorizonFormat.timestamp(end))", detail: "A 20 second fade-out starts automatically when enabled.")
                        } else if let remaining = player.sleepTimerStopAfterTracks {
                            activeCard("Stops after \(remaining) more track(s)", detail: "Counts natural track endings.")
                        } else if player.sleepTimerStopAtEndOfTrack {
                            activeCard("Stops at end of current track", detail: "Current queue playback pauses at the track boundary.")
                        }

                        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                            HorizonSectionHeader(title: "Timer")
                            HStack {
                                Text("\(Int(minutes)) minutes")
                                    .font(HorizonTypography.headline.font.monospacedDigit())
                                Spacer()
                                Stepper("Minutes", value: $minutes, in: 5...240, step: 5)
                                    .labelsHidden()
                            }
                            HStack(spacing: HorizonSpacing.x2) {
                                ForEach([15.0, 30.0, 45.0, 60.0], id: \.self) { preset in
                                    Button("\(Int(preset))m") {
                                        minutes = preset
                                        player.startSleepTimer(minutes: preset)
                                        dismiss()
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(palette.accentText.color)
                                }
                            }
                            Button("Start \(Int(minutes)) Minute Timer") {
                                player.startSleepTimer(minutes: minutes)
                                dismiss()
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                        }
                        .padding(HorizonSpacing.x4)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                            HorizonSectionHeader(title: "Track-Based")
                            HStack {
                                Text("Stop after \(trackCount) track\(trackCount == 1 ? "" : "s")")
                                    .font(HorizonTypography.callout.font)
                                Spacer()
                                Stepper("Tracks", value: $trackCount, in: 1...50)
                                    .labelsHidden()
                            }
                            Button("Start Track Count") {
                                player.stopAfterTracks(trackCount)
                                dismiss()
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                            Button("End of Current Track") {
                                player.stopAtEndOfCurrentTrack()
                                dismiss()
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                        }
                        .padding(HorizonSpacing.x4)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        Toggle("20 second fade-out before timer ends", isOn: $settings.sleepTimerFade)
                            .padding(HorizonSpacing.x4)
                            .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                        if player.hasActiveSleepTimer {
                            HStack(spacing: HorizonSpacing.x2) {
                                HorizonSecondaryButton("Extend +5 min", systemImage: "plus.circle") {
                                    player.extendSleepTimer(by: 300)
                                }
                                HorizonSecondaryButton("Cancel Timer", systemImage: "xmark.circle") {
                                    player.cancelSleepTimer()
                                }
                            }
                        }
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
            .navigationTitle("Sleep Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    private func activeCard(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
            Text(title)
                .font(HorizonTypography.headline.font)
                .foregroundStyle(palette.accentText.color)
            Text(detail)
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
        }
        .padding(HorizonSpacing.x4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }
}

struct BookmarksView: View {
    let trackID: UUID?
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedBookmark.time) private var allBookmarks: [SavedBookmark]
    @State private var showAdd = false
    @State private var bookmarkName = ""

    private var bookmarks: [SavedBookmark] {
        guard let trackID else { return [] }
        return allBookmarks.filter { $0.trackID == trackID }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                if bookmarks.isEmpty {
                    HorizonEmptyState(symbol: "bookmark", title: "No bookmarks", message: "Save a named timestamp in audiobooks or long mixes to jump back later.")
                } else {
                    List {
                        ForEach(bookmarks) { bookmark in
                            HStack {
                                Button {
                                    player.seek(to: bookmark.time)
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(bookmark.name)
                                                .font(HorizonTypography.body.font.weight(.medium))
                                                .foregroundStyle(palette.textPrimary.color)
                                            Text(HorizonFormat.duration(bookmark.time))
                                                .font(HorizonTypography.footnote.font.monospacedDigit())
                                                .foregroundStyle(palette.textSecondary.color)
                                        }
                                        Spacer()
                                        Image(systemName: "play.circle")
                                            .foregroundStyle(palette.accentText.color)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(palette.surface.color)
                            .swipeActions {
                                Button(role: .destructive) {
                                    modelContext.delete(bookmark)
                                    try? modelContext.save()
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Add") {
                        bookmarkName = "Bookmark \(bookmarks.count + 1) at \(HorizonFormat.duration(player.currentTime))"
                        showAdd = true
                    }
                    .disabled(trackID == nil || player.currentTrack == nil)
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .alert("New Bookmark", isPresented: $showAdd) {
                TextField("Name", text: $bookmarkName)
                Button("Save") { saveBookmark() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Saved at \(HorizonFormat.duration(player.currentTime))")
            }
        }
    }

    private func saveBookmark() {
        guard let trackID, let track = library.fetchTrack(id: trackID) else { return }
        let name = bookmarkName.trimmingCharacters(in: .whitespacesAndNewlines)
        let bookmark = SavedBookmark(trackID: trackID, name: name.isEmpty ? "Bookmark" : name, time: player.currentTime)
        modelContext.insert(bookmark)
        try? modelContext.save()
        library.diagnostics.log("Bookmark saved for \(track.title) at \(HorizonFormat.duration(bookmark.time))")
    }
}

struct QueueView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .inactive
    @State private var showSavePlaylist = false
    @State private var playlistName = ""

    private var contextRemaining: [UUID] {
        guard let index = player.contextIndex, player.contextTrackIDs.indices.contains(index + 1) else { return [] }
        return Array(player.contextTrackIDs[(index + 1)...])
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                List {
                    if let current = player.currentTrack {
                        Section("Now Playing") {
                            HStack(spacing: HorizonSpacing.x3) {
                                ArtworkView(key: current.artworkKey, size: 44, cornerRadius: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(current.title)
                                        .font(HorizonTypography.body.font.weight(.semibold))
                                        .foregroundStyle(palette.textPrimary.color)
                                        .lineLimit(1)
                                    Text(current.artist)
                                        .font(HorizonTypography.caption.font)
                                        .foregroundStyle(palette.textSecondary.color)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.circle")
                                    .foregroundStyle(palette.accentText.color)
                            }
                        }
                        .listRowBackground(palette.surface.color)
                    }

                    Section {
                        if player.upNext.isEmpty {
                            Text("Nothing queued manually. Choose Play Next or Add to Queue from any track menu.")
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.textSecondary.color)
                        } else {
                            ForEach(Array(player.upNext.enumerated()), id: \.offset) { index, id in
                                queueRow(id: id, index: index)
                            }
                            .onDelete { offsets in player.removeUpNext(at: offsets) }
                            .onMove { source, destination in player.moveUpNext(from: source, to: destination) }
                        }
                    } header: {
                        Text("Up Next (Manual)")
                    }
                    .listRowBackground(palette.surface.color)

                    if !contextRemaining.isEmpty {
                        Section("Playing From (Context)") {
                            ForEach(Array(contextRemaining.enumerated()), id: \.offset) { _, id in
                                queueRow(id: id, index: nil)
                            }
                        }
                        .listRowBackground(palette.surface.color)
                    }

                    if !player.history.isEmpty {
                        Section("History") {
                            ForEach(Array(player.history.reversed().prefix(30).enumerated()), id: \.offset) { _, id in
                                if let track = player.displayTrack(for: id) {
                                    HStack(spacing: HorizonSpacing.x3) {
                                        ArtworkView(key: track.artworkKey, size: 36, cornerRadius: 6)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(track.title)
                                                .font(HorizonTypography.footnote.font.weight(.medium))
                                                .foregroundStyle(palette.textSecondary.color)
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(HorizonTypography.caption.font)
                                                .foregroundStyle(palette.textTertiary.color)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                }
                            }
                        }
                        .listRowBackground(palette.surface.color)
                    }

                    Section {
                        Button {
                            player.clearQueue()
                        } label: {
                            Label("Clear Queue", systemImage: "xmark.circle")
                                .foregroundStyle(palette.destructive.color)
                        }
                        if player.canUndoClearQueue {
                            Button {
                                player.undoClearQueue()
                            } label: {
                                Label("Undo Clear Queue", systemImage: "arrow.uturn.backward")
                                    .foregroundStyle(palette.accentText.color)
                            }
                        }
                        Button {
                            playlistName = "Queue \(Date().formatted(date: .abbreviated, time: .shortened))"
                            showSavePlaylist = true
                        } label: {
                            Label("Save Queue as Playlist", systemImage: "text.badge.plus")
                                .foregroundStyle(palette.accentText.color)
                        }
                        .disabled(player.currentTrack == nil && player.upNext.isEmpty && contextRemaining.isEmpty)
                    }
                    .listRowBackground(palette.surface.color)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.editMode, $editMode)
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(editMode == .active ? "Done" : "Edit") {
                        editMode = editMode == .active ? .inactive : .active
                    }
                    .disabled(player.upNext.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } }
            }
            .alert("Save Queue as Playlist", isPresented: $showSavePlaylist) {
                TextField("Playlist name", text: $playlistName)
                Button("Save") { saveQueuePlaylist() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private func queueRow(id: UUID, index: Int?) -> some View {
        if let track = player.displayTrack(for: id) {
            Button {
                player.playQueued(id)
            } label: {
                HStack(spacing: HorizonSpacing.x3) {
                    ArtworkView(key: track.artworkKey, size: 36, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(HorizonTypography.footnote.font.weight(.medium))
                            .foregroundStyle(track.isAvailable ? palette.textPrimary.color : palette.textTertiary.color)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(HorizonTypography.caption.font)
                            .foregroundStyle(palette.textSecondary.color)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(HorizonFormat.duration(track.duration))
                        .font(HorizonTypography.caption.font.monospacedDigit())
                        .foregroundStyle(palette.textTertiary.color)
                }
            }
            .buttonStyle(.plain)
        } else {
            Text("Unavailable track")
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textTertiary.color)
        }
    }

    private func saveQueuePlaylist() {
        let name = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var ids: [UUID] = []
        if let current = player.currentTrack { ids.append(current.id) }
        ids.append(contentsOf: player.upNext)
        ids.append(contentsOf: contextRemaining)
        let playlist = Playlist(name: name, trackIDs: ids)
        library.context.insert(playlist)
        try? library.context.save()
        dismiss()
    }
}
