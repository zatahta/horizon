import SwiftUI

struct StorageCacheView: View {
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @State private var breakdown = StorageBreakdown()
    @State private var message = ""
    @State private var corruptIDs: [UUID] = []
    @State private var isWorking = false

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                        HorizonSectionHeader(title: "Storage Breakdown")
                        row("Imported media", bytes: breakdown.mediaBytes)
                        row("Artwork cache", bytes: breakdown.artworkBytes)
                        row("Waveform cache", bytes: breakdown.waveformBytes)
                        row("Local backup snapshots", bytes: breakdown.backupBytes)
                        Divider().background(palette.hairline.color)
                        row("Total", bytes: breakdown.totalBytes, bold: true)
                    }
                    .padding(HorizonSpacing.x4)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                    .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                    VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                        HorizonSectionHeader(title: "Maintenance")
                        HorizonSecondaryButton("Clear Artwork & Waveform Caches", systemImage: "trash") {
                            Task {
                                isWorking = true
                                await library.clearArtworkAndWaveformCaches()
                                message = library.lastScanMessage ?? "Caches cleared."
                                refresh()
                                isWorking = false
                            }
                        }
                        HorizonSecondaryButton("Scan Missing / Offline Tracks", systemImage: "externaldrive.badge.exclamationmark") {
                            library.rescanAvailability()
                            let removed = library.purgeUnavailableTracks()
                            message = removed == 0 ? "No missing tracks found." : "Removed \(removed) missing track record(s)."
                            refresh()
                        }
                        HorizonSecondaryButton("Scan Corrupt Files", systemImage: "waveform.badge.exclamationmark") {
                            Task {
                                isWorking = true
                                corruptIDs = await library.findCorruptTrackIDs()
                                message = library.lastScanMessage ?? ""
                                isWorking = false
                            }
                        }
                        if !corruptIDs.isEmpty {
                            Button(role: .destructive) {
                                for id in corruptIDs {
                                    if let track = library.fetchTrack(id: id) {
                                        library.deleteTrack(track)
                                    }
                                }
                                corruptIDs = []
                                message = "Removed corrupt track records."
                                refresh()
                            } label: {
                                Label("Remove \(corruptIDs.count) Corrupt Record(s)", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        if isWorking {
                            ProgressView().tint(palette.accentText.color)
                        }
                        if !message.isEmpty {
                            Text(message)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.accentText.color)
                        }
                    }
                    .padding(HorizonSpacing.x4)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                    .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                    Text("Caches are rebuildable. Clearing artwork or waveforms never touches imported media or metadata.")
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textTertiary.color)
                        .padding(.horizontal, HorizonSpacing.x1)
                }
                .padding(HorizonSpacing.x4)
            }
        }
        .navigationTitle("Storage & Cache")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refresh() }
    }

    private func refresh() {
        breakdown = library.storageBreakdown()
    }

    private func row(_ title: String, bytes: Int64, bold: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(bold ? HorizonTypography.callout.font.weight(.semibold) : HorizonTypography.callout.font)
                .foregroundStyle(palette.textPrimary.color)
            Spacer()
            Text(HorizonFormat.bytes(bytes))
                .font(HorizonTypography.callout.font.monospacedDigit().weight(bold ? .semibold : .regular))
                .foregroundStyle(palette.textSecondary.color)
        }
    }
}
