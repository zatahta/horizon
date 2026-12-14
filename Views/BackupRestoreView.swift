import SwiftUI
import UniformTypeIdentifiers

struct BackupRestoreView: View {
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette
    @State private var shareItems: [Any]?
    @State private var showImporter = false
    @State private var report: BackupRestoreReport?
    @State private var message: String?
    @State private var snapshots: [URL] = []

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
                        HorizonSectionHeader(title: "Portable Backup")
                        Text("Exports playlists, smart rules, favorites, ratings, play/skip counts, history, lyrics edits and offsets, bookmarks, A-B loops, EQ presets, and settings as JSON. Tracks are matched after reinstall by filename, duration, title, and artist — never by UUID or sandbox path.")
                            .font(HorizonTypography.callout.font)
                            .foregroundStyle(palette.textSecondary.color)
                            .lineSpacing(3)
                        Text("Audio files are not included in the backup; keep your source files in Files, iCloud Drive, or your linked folder.")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textTertiary.color)
                        HStack(spacing: HorizonSpacing.x2) {
                            Button {
                                exportBackup()
                            } label: {
                                Label("Export Backup", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())

                            Button {
                                showImporter = true
                            } label: {
                                Label("Import Backup", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(HorizonPrimaryButtonStyle())
                        }
                        if let last = settings.lastBackupDate {
                            Text("Last backup: \(HorizonFormat.timestamp(last))")
                                .font(HorizonTypography.footnote.font.monospacedDigit())
                                .foregroundStyle(palette.textSecondary.color)
                        }
                    }
                    .padding(HorizonSpacing.x4)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                    .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                    if let report {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            Text("Restore Result")
                                .font(HorizonTypography.headline.font)
                                .foregroundStyle(palette.textPrimary.color)
                            Text(report.summary)
                                .font(HorizonTypography.callout.font)
                                .foregroundStyle(palette.textSecondary.color)
                        }
                        .padding(HorizonSpacing.x4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                    }

                    VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                        Toggle("Automatic local snapshots", isOn: $settings.backupReminder)
                            .font(HorizonTypography.callout.font)
                        Text("Horizon writes a local snapshot when the app goes to the background and keeps the latest three inside Application Support.")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textTertiary.color)
                        if snapshots.isEmpty {
                            Text("No automatic snapshots yet.")
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.textSecondary.color)
                        } else {
                            ForEach(snapshots, id: \.self) { url in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(url.lastPathComponent)
                                            .font(HorizonTypography.footnote.font.monospacedDigit())
                                            .foregroundStyle(palette.textPrimary.color)
                                        Text(HorizonFormat.bytes(Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)))
                                            .font(HorizonTypography.caption.font)
                                            .foregroundStyle(palette.textSecondary.color)
                                    }
                                    Spacer()
                                    Button("Restore") {
                                        restore(from: url)
                                    }
                                    .font(HorizonTypography.footnote.font.weight(.semibold))
                                    .foregroundStyle(palette.accentText.color)
                                }
                            }
                        }
                    }
                    .padding(HorizonSpacing.x4)
                    .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
                    .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))

                    if let message {
                        Text(message)
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.accentText.color)
                    }
                }
                .padding(HorizonSpacing.x4)
            }
        }
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            snapshots = BackupService.automaticSnapshotFiles(library: library)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { restore(from: url) }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(items: shareItems).presentationDetents([.medium, .large])
            }
        }
    }

    private func exportBackup() {
        do {
            let url = try BackupService.exportArchive(library: library, settings: settings)
            shareItems = [url]
            message = "Backup created: \(url.lastPathComponent)"
        } catch {
            message = "Backup failed: \(error.localizedDescription)"
        }
    }

    private func restore(from url: URL) {
        do {
            report = try BackupService.restore(from: url, library: library, settings: settings)
            snapsRefresh()
            message = "Restore complete."
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
    }

    private func snapsRefresh() {
        snapshots = BackupService.automaticSnapshotFiles(library: library)
    }
}
