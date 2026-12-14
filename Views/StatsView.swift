import SwiftData
import SwiftUI

struct StatsView: View {
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PlayEvent.playedAt, order: .reverse) private var events: [PlayEvent]
    @Query private var tracks: [Track]
    @State private var shareItems: [Any]?
    @State private var showResetConfirm = false

    private var totalListening: Double { events.reduce(0) { $0 + $1.secondsPlayed } }
    private var skippedCount: Int { events.filter { $0.skipped }.count }
    private var completedCount: Int { events.filter { $0.completed }.count }
    private var completionRate: Double {
        guard !events.isEmpty else { return 0 }
        return Double(completedCount) / Double(events.count)
    }

    private var topSongs: [(String, Int)] {
        Dictionary(grouping: events, by: \.title).mapValues { $0.count }
            .map { ($0.key.isEmpty ? "Unknown Track" : $0.key, $0.value) }
            .sorted { $0.1 > $1.1 }
            .prefix(5).map { $0 }
    }

    private var topArtists: [(String, Int)] {
        Dictionary(grouping: events, by: \.artist).mapValues { $0.count }
            .map { ($0.key.isEmpty ? "Unknown Artist" : $0.key, $0.value) }
            .sorted { $0.1 > $1.1 }
            .prefix(5).map { $0 }
    }

    private var topAlbums: [(String, Int)] {
        Dictionary(grouping: events, by: \.album).mapValues { $0.count }
            .map { ($0.key.isEmpty ? "Unknown Album" : $0.key, $0.value) }
            .sorted { $0.1 > $1.1 }
            .prefix(5).map { $0 }
    }

    private var timeline: [(Date, Int)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var buckets: [(Date, Int)] = []
        for offset in stride(from: 13, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                let count = events.filter { calendar.isDate($0.playedAt, inSameDayAs: day) }.count
                buckets.append((day, count))
            }
        }
        return buckets
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                HStack(spacing: HorizonSpacing.x3) {
                    statCard(title: "Songs", value: "\(tracks.count)")
                    statCard(title: "Listened", value: HorizonFormat.listeningTime(totalListening))
                }
                HStack(spacing: HorizonSpacing.x3) {
                    statCard(title: "Plays", value: "\(events.count - skippedCount)")
                    statCard(title: "Completion", value: String(format: "%.0f%%", completionRate * 100))
                }

                HStack(spacing: HorizonSpacing.x3) {
                    statLine(title: "Skipped", value: "\(skippedCount)")
                    statLine(title: "History events", value: "\(events.count)")
                }

                HorizonSectionHeader(title: "Listening Timeline · 14 Days")
                timelineView

                if !topSongs.isEmpty {
                    HorizonSectionHeader(title: "Top Songs")
                    rankedList(topSongs)
                }
                if !topArtists.isEmpty {
                    HorizonSectionHeader(title: "Top Artists")
                    rankedList(topArtists)
                }
                if !topAlbums.isEmpty {
                    HorizonSectionHeader(title: "Top Albums")
                    rankedList(topAlbums)
                }

                HStack(spacing: HorizonSpacing.x2) {
                    HorizonSecondaryButton("Export JSON", systemImage: "square.and.arrow.up") { exportStats(format: "json") }
                    HorizonSecondaryButton("Export CSV", systemImage: "tablecells") { exportStats(format: "csv") }
                }
                .padding(.top, HorizonSpacing.x1)

                HorizonSecondaryButton("Reset Stats", systemImage: "arrow.counterclockwise") { showResetConfirm = true }
            }
            .padding(.horizontal, HorizonSpacing.x4)
            .padding(.top, HorizonSpacing.x2)
            .padding(.bottom, 150)
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(items: shareItems)
                    .presentationDetents([.medium, .large])
            }
        }
        .confirmationDialog("Reset all listening statistics?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset Statistics", role: .destructive) { resetStats() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Play counts, skip counts, last played dates, and play history will be cleared.")
        }
    }

    private func statCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
            Text(title)
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
            Text(value)
                .font(HorizonTypography.title.font.monospacedDigit())
                .foregroundStyle(palette.textPrimary.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private func statLine(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
            Spacer()
            Text(value)
                .font(HorizonTypography.footnote.font.monospacedDigit())
                .foregroundStyle(palette.textPrimary.color)
        }
        .frame(maxWidth: .infinity)
    }

    private var timelineView: some View {
        let maxCount = max(timeline.map(\.1).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(timeline.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(item.1 > 0 ? palette.accentFill.color : palette.surface.color)
                        .frame(height: max(6, CGFloat(item.1) / CGFloat(maxCount) * 76))
                    Text(dayLabel(item.0))
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(palette.textTertiary.color)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(HorizonSpacing.x3)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Fourteen day listening timeline")
    }

    private func dayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func rankedList(_ items: [(String, Int)]) -> some View {
        let maxValue = max(items.map(\.1).max() ?? 1, 1)
        return VStack(spacing: HorizonSpacing.x2) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.0)
                            .font(HorizonTypography.callout.font.weight(.medium))
                            .foregroundStyle(palette.textPrimary.color)
                            .lineLimit(1)
                        Spacer()
                        Text("\(item.1)")
                            .font(HorizonTypography.footnote.font.monospacedDigit())
                            .foregroundStyle(palette.textSecondary.color)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.surface.color)
                            Capsule().fill(palette.accentFill.color.opacity(0.8))
                                .frame(width: max(8, proxy.size.width * CGFloat(item.1) / CGFloat(maxValue)))
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(HorizonSpacing.x3)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private func exportStats(format: String) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonStats", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("horizon-stats.\(format)")
        let content: String
        if format == "csv" {
            var lines = ["track_id,title,artist,album,played_at,seconds_played,completed,skipped"]
            let formatter = ISO8601DateFormatter()
            for event in events {
                let fields = [
                    event.trackID.uuidString,
                    event.title.replacingOccurrences(of: "\"", with: "\"\""),
                    event.artist.replacingOccurrences(of: "\"", with: "\"\""),
                    event.album.replacingOccurrences(of: "\"", with: "\"\""),
                    formatter.string(from: event.playedAt),
                    String(format: "%.2f", event.secondsPlayed),
                    event.completed ? "true" : "false",
                    event.skipped ? "true" : "false"
                ]
                lines.append(fields.map { "\"\($0)\"" }.joined(separator: ","))
            }
            content = lines.joined(separator: "\n")
        } else {
            let payload: [[String: Any]] = events.map { event in
                [
                    "trackID": event.trackID.uuidString,
                    "title": event.title,
                    "artist": event.artist,
                    "album": event.album,
                    "playedAt": ISO8601DateFormatter().string(from: event.playedAt),
                    "secondsPlayed": event.secondsPlayed,
                    "completed": event.completed,
                    "skipped": event.skipped
                ]
            }
            if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
               let string = String(data: data, encoding: .utf8) {
                content = string
            } else {
                content = "[]"
            }
        }
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            shareItems = [url]
        } catch {
            library.diagnostics.log("Stats export failed: \(error.localizedDescription)", level: .error)
        }
    }

    private func resetStats() {
        for event in events {
            modelContext.delete(event)
        }
        for track in tracks {
            track.playCount = 0
            track.skipCount = 0
            track.lastPlayedAt = nil
        }
        try? modelContext.save()
    }
}
