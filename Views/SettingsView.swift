import SwiftData
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var library: LibraryService
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $settings.appearance) {
                        ForEach(HorizonAppearance.allCases) { appearance in
                            Text(appearance.title).tag(appearance)
                        }
                    }
                }

                Section("Audio") {
                    NavigationLink {
                        EQView()
                    } label: {
                        Label("Equalizer & Presets", systemImage: "slider.vertical.3")
                    }
                    Picker("ReplayGain", selection: $settings.replayGainMode) {
                        ForEach(ReplayGainMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    if settings.replayGainMode != .off {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
                            HStack {
                                Text("Fallback gain")
                                Spacer()
                                Text(String(format: "%+.1f dB", settings.replayGainFallback))
                                    .font(HorizonTypography.footnote.font.monospacedDigit())
                                    .foregroundStyle(palette.textSecondary.color)
                            }
                            Slider(value: $settings.replayGainFallback, in: -12...12, step: 0.5)
                                .tint(palette.accentText.color)
                        }
                    }
                    Toggle("Limit app output level", isOn: Binding(
                        get: { settings.outputLevel < 0.999 },
                        set: { settings.outputLevel = $0 ? 0.8 : 1.0 }
                    ))
                    if settings.outputLevel < 0.999 {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
                            HStack {
                                Text("Output ceiling")
                                Spacer()
                                Text("\(Int(settings.outputLevel * 100))%")
                                    .font(HorizonTypography.footnote.font.monospacedDigit())
                                    .foregroundStyle(palette.textSecondary.color)
                            }
                            Slider(value: $settings.outputLevel, in: 0.1...1.0, step: 0.05)
                                .tint(palette.accentText.color)
                        }
                    }
                }

                Section("Lyrics") {
                    Toggle("Search LRCLIB automatically", isOn: $settings.autoSearchLyrics)
                    VStack(alignment: .leading, spacing: HorizonSpacing.x1) {
                        HStack {
                            Text("Lyrics font size")
                            Spacer()
                            Text("\(Int(settings.lyricsFontSize)) pt")
                                .font(HorizonTypography.footnote.font.monospacedDigit())
                                .foregroundStyle(palette.textSecondary.color)
                        }
                        Slider(value: $settings.lyricsFontSize, in: 16...38, step: 1)
                            .tint(palette.accentText.color)
                    }
                }

                Section("Playback") {
                    Picker("Lock Screen buttons", selection: $settings.lockScreenSkipMode) {
                        Text("Previous / Next").tag(false)
                        Text("Skip ± interval").tag(true)
                    }
                    Picker("Skip interval", selection: $settings.skipInterval) {
                        Text("5 seconds").tag(5.0)
                        Text("10 seconds").tag(10.0)
                        Text("15 seconds").tag(15.0)
                        Text("30 seconds").tag(30.0)
                    }
                    Picker("On tap track", selection: $settings.onTapBehavior) {
                        ForEach(OnTapTrackBehavior.allCases, id: \.self) { behavior in
                            Text(behavior.title).tag(behavior)
                        }
                    }
                    Toggle("Hide titles and artwork on Lock Screen", isOn: $settings.privacyMode)
                    Toggle("Avoid same artist back-to-back in shuffle", isOn: $settings.avoidSameArtistInShuffle)
                    Toggle("Weight unplayed and higher-rated tracks in shuffle", isOn: $settings.weightUnplayedInShuffle)
                }

                Section("Display") {
                    Toggle("Show play counts", isOn: $settings.showPlayCount)
                    Toggle("Show track duration", isOn: $settings.showDuration)
                    Toggle("Keep screen awake while Now Playing is open", isOn: $settings.keepScreenAwake)
                }

                Section("Library & Data") {
                    NavigationLink {
                        StorageCacheView()
                    } label: {
                        Label("Storage & Cache Manager", systemImage: "internaldrive")
                    }
                    NavigationLink {
                        BackupRestoreView()
                    } label: {
                        Label("Backup & Restore", systemImage: "arrow.triangle.2.circlepath")
                    }
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Label("Diagnostics Logs", systemImage: "doc.text.magnifyingglass")
                    }
                }

                Section("About") {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About Horizon & Licenses", systemImage: "info.circle")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.color)
            .navigationTitle("Settings")
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 128)
            }
        }
    }
}
