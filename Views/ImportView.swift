import CoreImage
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var wifi: WiFiTransferService
    @Environment(\.horizonPalette) private var palette

    @State private var showFileImporter = false
    @State private var showFolderImporter = false
    @State private var showRelinkImporter = false
    @State private var importerError: String?
    @State private var relinkMessage: String?

    private var audioTypes: [UTType] {
        var types: [UTType] = [.audio]
        for ext in MetadataExtractor.supportedExtensions {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        var seen = Set<String>()
        return types.filter { seen.insert($0.identifier).inserted }
    }

    private var modeBinding: Binding<ImportMode> {
        Binding(
            get: { settings.importCopyMode ? .copy : .link },
            set: { settings.importCopyMode = ($0 == .copy) }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                        filesSection
                        if library.importProgress.isImporting || library.importSummary != nil {
                            progressSection
                        }
                        wifiSection
                        supportedSection
                    }
                    .padding(.horizontal, HorizonSpacing.x4)
                    .padding(.top, HorizonSpacing.x2)
                    .padding(.bottom, 150)
                }
            }
            .navigationTitle("Import")
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: audioTypes, allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    let mode = settings.importCopyMode ? ImportMode.copy : ImportMode.link
                    Task { await library.importFiles(urls, mode: mode) }
                case .failure(let error):
                    importerError = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $showFolderImporter, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let mode = settings.importCopyMode ? ImportMode.copy : ImportMode.link
                    Task { await library.importFolder(at: url, mode: mode) }
                case .failure(let error):
                    importerError = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $showRelinkImporter, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    Task {
                        let count = await library.relinkFolder(at: url)
                        relinkMessage = count > 0 ? "Relinked \(count) track(s)." : (library.lastScanMessage ?? "No offline tracks could be relinked.")
                    }
                case .failure(let error):
                    importerError = error.localizedDescription
                }
            }
            .alert("Import Error", isPresented: Binding(get: { importerError != nil }, set: { if !$0 { importerError = nil } })) {
                Button("OK", role: .cancel) { importerError = nil }
            } message: {
                Text(importerError ?? "")
            }
            .onChange(of: wifi.isRunning) { _, running in
                UIApplication.shared.isIdleTimerDisabled = running || settings.keepScreenAwake
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    private var filesSection: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            HorizonSectionHeader(title: "Files")
            Text("Add music from Files, iCloud Drive, an external USB-C drive, SD card, or a cloud provider app installed on this device.")
                .font(HorizonTypography.callout.font)
                .foregroundStyle(palette.textSecondary.color)
                .lineSpacing(3)

            Picker("Storage Mode", selection: modeBinding) {
                ForEach(ImportMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(modeBinding.wrappedValue.detail)
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textTertiary.color)

            VStack(spacing: HorizonSpacing.x2) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Choose Audio Files", systemImage: "doc.badge.plus")
                }
                .buttonStyle(HorizonPrimaryButtonStyle())

                Button {
                    showFolderImporter = true
                } label: {
                    Label("Import Folder", systemImage: "folder.badge.plus")
                }
                .buttonStyle(HorizonPrimaryButtonStyle())
            }

            HorizonSecondaryButton("Relink Offline Folder", systemImage: "folder.badge.gearshape") {
                showRelinkImporter = true
            }
            if let relinkMessage {
                Text(relinkMessage)
                    .font(HorizonTypography.footnote.font)
                    .foregroundStyle(palette.accentText.color)
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var progressSection: some View {
        let progress = library.importProgress
        return VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
            if progress.isImporting {
                HStack {
                    Text("Importing")
                        .font(HorizonTypography.headline.font)
                        .foregroundStyle(palette.textPrimary.color)
                    Spacer()
                    Button("Cancel") { library.cancelImport() }
                        .font(HorizonTypography.callout.font)
                        .foregroundStyle(palette.destructive.color)
                }
                ProgressView(value: progress.fraction)
                    .tint(palette.accentFill.color)
                Text("\(progress.completed) of \(progress.total) · \(progress.currentName)")
                    .font(HorizonTypography.footnote.font.monospacedDigit())
                    .foregroundStyle(palette.textSecondary.color)
                    .lineLimit(1)
            } else if let summary = library.importSummary {
                Text("Import Summary")
                    .font(HorizonTypography.headline.font)
                    .foregroundStyle(palette.textPrimary.color)
                Text("\(summary.imported) imported · \(summary.skipped) skipped as duplicates · \(summary.failed) failed")
                    .font(HorizonTypography.callout.font.monospacedDigit())
                    .foregroundStyle(palette.textSecondary.color)
                if !summary.errors.isEmpty {
                    VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
                        ForEach(Array(summary.errors.prefix(8).enumerated()), id: \.offset) { _, message in
                            Text(message)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.destructive.color)
                        }
                        if summary.errors.count > 8 {
                            Text("+ \(summary.errors.count - 8) more")
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.textTertiary.color)
                        }
                    }
                }
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var wifiSection: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            HorizonSectionHeader(title: "Computer / Android · Wi-Fi")
            Text("Start a temporary local web page, then open the address from a computer or Android phone on the same Wi-Fi network. The PIN stays on this device.")
                .font(HorizonTypography.callout.font)
                .foregroundStyle(palette.textSecondary.color)
                .lineSpacing(3)

            if wifi.isRunning {
                HStack(alignment: .top, spacing: HorizonSpacing.x4) {
                    if let qr = makeQRCode(from: wifi.addressText) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 132, height: 132)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous))
                            .accessibilityLabel("QR code for upload page")
                    }
                    VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                        Text("PIN \(wifi.pin)")
                            .font(HorizonTypography.headline.font.monospacedDigit())
                            .foregroundStyle(palette.textPrimary.color)
                        Text(wifi.addressText)
                            .font(HorizonTypography.caption.font.monospaced())
                            .foregroundStyle(palette.textSecondary.color)
                            .textSelection(.enabled)
                        Text(wifi.uploadedCount == 0 ? wifi.statusMessage : "\(wifi.uploadedCount) upload(s) received. \(wifi.statusMessage)")
                            .font(HorizonTypography.footnote.font)
                            .foregroundStyle(palette.textTertiary.color)
                    }
                }
                Button {
                    wifi.stop()
                } label: {
                    Label("Stop Wi-Fi Server", systemImage: "stop.circle")
                }
                .buttonStyle(HorizonPrimaryButtonStyle())
                Text("The server runs only while Horizon is open in the foreground. Keep this screen awake while transferring.")
                    .font(HorizonTypography.footnote.font)
                    .foregroundStyle(palette.textTertiary.color)
            } else {
                Button {
                    wifi.start(library: library)
                } label: {
                    Label("Start Wi-Fi Upload Server", systemImage: "wifi")
                }
                .buttonStyle(HorizonPrimaryButtonStyle())
                if !wifi.statusMessage.isEmpty {
                    Text(wifi.statusMessage)
                        .font(HorizonTypography.footnote.font)
                        .foregroundStyle(palette.textSecondary.color)
                }
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var supportedSection: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
            HorizonSectionHeader(title: "Formats")
            Text("FLAC, ALAC, WAV, AIFF, CAF, MP3, AAC/M4A, M4B, Ogg Vorbis, Opus, APE, WavPack, Musepack, TTA, DSF, DFF and WMA where decode is available. SACD .iso images are skipped. Formats Core Audio cannot open directly are decoded once to FLAC inside the app using SFBAudioEngine.")
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
                .lineSpacing(3)
        }
        .padding(.horizontal, HorizonSpacing.x1)
    }

    private func makeQRCode(from string: String) -> UIImage? {
        let data = Data(string.utf8)
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
