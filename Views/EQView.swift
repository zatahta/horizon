import SwiftUI
import UniformTypeIdentifiers

struct EQView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @State private var showSavePreset = false
    @State private var presetName = ""
    @State private var showAutoEQImporter = false
    @State private var shareItems: [Any]?
    @State private var message: String?

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                    headerCard
                    bandsCard
                    presetsCard
                    autoEQCard
                }
                .padding(.horizontal, HorizonSpacing.x4)
                .padding(.top, HorizonSpacing.x2)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Equalizer")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Save EQ Preset", isPresented: $showSavePreset) {
            TextField("Preset name", text: $presetName)
            Button("Save") {
                settings.saveCurrentEQPreset(name: presetName)
                presetName = ""
                message = "Preset saved."
            }
            Button("Cancel", role: .cancel) {}
        }
        .fileImporter(isPresented: $showAutoEQImporter, allowedContentTypes: [.plainText, .text, .data], allowsMultipleSelection: false) { result in
            importAutoEQ(result)
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(items: shareItems).presentationDetents([.medium, .large])
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            Toggle("Enable 10-band EQ", isOn: $settings.eqEnabled)
                .font(HorizonTypography.headline.font)
            HStack {
                Text("Current preset")
                    .font(HorizonTypography.callout.font)
                    .foregroundStyle(palette.textSecondary.color)
                Spacer()
                Menu {
                    ForEach(settings.allEQPresets) { preset in
                        Button {
                            settings.applyEQPreset(preset)
                        } label: {
                            Label(preset.name, systemImage: settings.selectedEQPresetName == preset.name ? "checkmark" : "slider.horizontal.3")
                        }
                    }
                } label: {
                    Text(settings.selectedEQPresetName)
                        .font(HorizonTypography.callout.font.weight(.semibold))
                        .foregroundStyle(palette.accentText.color)
                }
            }
            VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
                HStack {
                    Text("Preamp")
                        .font(HorizonTypography.callout.font)
                    Spacer()
                    Text(String(format: "%+.1f dB", settings.eqPreamp))
                        .font(HorizonTypography.footnote.font.monospacedDigit())
                        .foregroundStyle(palette.textSecondary.color)
                }
                Slider(value: Binding(
                    get: { settings.eqPreamp },
                    set: { newValue in
                        settings.eqPreamp = newValue
                        settings.selectedEQPresetName = "Custom"
                    }
                ), in: -12...12, step: 0.5)
                .tint(palette.accentText.color)
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var bandsCard: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            ForEach(0..<10, id: \.self) { index in
                HStack(spacing: HorizonSpacing.x3) {
                    Text(frequencyLabel(index))
                        .font(HorizonTypography.footnote.font.monospacedDigit())
                        .foregroundStyle(palette.textSecondary.color)
                        .frame(width: 48, alignment: .leading)
                    Slider(value: Binding(
                        get: { settings.eqGains[index] },
                        set: { newValue in
                            var gains = settings.eqGains
                            gains[index] = newValue
                            settings.eqGains = gains
                            settings.selectedEQPresetName = "Custom"
                        }
                    ), in: -12...12, step: 0.5)
                    .tint(palette.accentText.color)
                    Text(String(format: "%+.1f", settings.eqGains[index]))
                        .font(HorizonTypography.footnote.font.monospacedDigit())
                        .foregroundStyle(palette.textPrimary.color)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            HorizonSectionHeader(title: "Presets")
            HStack(spacing: HorizonSpacing.x2) {
                HorizonSecondaryButton("Save Preset", systemImage: "plus") {
                    presetName = settings.selectedEQPresetName == "Custom" ? "" : settings.selectedEQPresetName + " Copy"
                    showSavePreset = true
                }
                HorizonSecondaryButton("Reset", systemImage: "arrow.counterclockwise") {
                    settings.resetEQ()
                }
            }
            if !settings.customEQPresets.isEmpty {
                ForEach(settings.customEQPresets) { preset in
                    HStack {
                        Text(preset.name)
                            .font(HorizonTypography.callout.font)
                            .foregroundStyle(palette.textPrimary.color)
                        Spacer()
                        Button("Apply") { settings.applyEQPreset(preset) }
                            .font(HorizonTypography.footnote.font.weight(.semibold))
                            .foregroundStyle(palette.accentText.color)
                        Button(role: .destructive) { settings.deleteCustomEQPreset(preset) } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.destructive.color)
                    }
                }
            }
            if let message {
                Text(message)
                    .font(HorizonTypography.footnote.font)
                    .foregroundStyle(palette.accentText.color)
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private var autoEQCard: some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x3) {
            HorizonSectionHeader(title: "AutoEQ Import / Export")
            Text("Import an AutoEQ GraphicEQ or ParametricEQ .txt file. Graphic bands are mapped to the nearest of Horizon's 10 fixed frequencies.")
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
                .lineSpacing(3)
            HStack(spacing: HorizonSpacing.x2) {
                HorizonSecondaryButton("Import AutoEQ", systemImage: "square.and.arrow.down") {
                    showAutoEQImporter = true
                }
                HorizonSecondaryButton("Share Preset", systemImage: "square.and.arrow.up") {
                    exportPreset()
                }
            }
        }
        .padding(HorizonSpacing.x4)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private func frequencyLabel(_ index: Int) -> String {
        let frequency = EQPreset.bandFrequencies[index]
        if frequency >= 1000 {
            return String(format: "%.0fk", frequency / 1000)
        }
        return String(format: "%.0f", frequency)
    }

    private func importAutoEQ(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
                message = "Could not read that file as UTF-8 text."
                return
            }
            guard let preset = AutoEQParser.parse(text) else {
                message = "No GraphicEQ or ParametricEQ lines were found."
                return
            }
            settings.applyEQPreset(preset)
            message = "Imported \(preset.name)."
        case .failure(let error):
            message = error.localizedDescription
        }
    }

    private func exportPreset() {
        let preset = EQPreset(
            name: settings.selectedEQPresetName,
            gains: settings.eqGains.map(Float.init),
            preamp: Float(settings.eqPreamp)
        ).normalized()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(preset) else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonEQ", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("horizon-eq-preset.json")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = [url]
        } catch {
            message = "Could not export preset."
        }
    }
}
