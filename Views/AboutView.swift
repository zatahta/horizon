import SwiftUI

struct AboutView: View {
    @Environment(\.horizonPalette) private var palette
    private let info = HorizonBuildInfo.current

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: HorizonSpacing.x4) {
                    VStack(spacing: HorizonSpacing.x3) {
                        Image(systemName: "waveform")
                            .font(.system(size: 40, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(palette.accentText.color)
                            .frame(width: 92, height: 92)
                            .background(RoundedRectangle(cornerRadius: HorizonRadius.extraLarge, style: .continuous).fill(palette.surface.color))
                            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.extraLarge, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                        Text(info.displayName)
                            .font(HorizonTypography.title.font)
                            .foregroundStyle(palette.textPrimary.color)
                        Text("Version \(info.versionSummary) · \(info.bundleIdentifier)")
                            .font(HorizonTypography.footnote.font.monospacedDigit())
                            .foregroundStyle(palette.textSecondary.color)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, HorizonSpacing.x4)

                    aboutSection(title: "About") {
                        Text("Horizon is an offline-first music player built for local files: FLAC, ALAC, WAV, AIFF, MP3, AAC/M4A, M4B, Ogg, Opus, APE, WavPack, Musepack, TTA, and DSD formats. It never uploads your library. Online lyric lookup only happens when you enable it or tap Search Online.")
                            .font(HorizonTypography.callout.font)
                            .foregroundStyle(palette.textSecondary.color)
                            .lineSpacing(3)
                    }

                    aboutSection(title: "Open-Source Software") {
                        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                            licenseRow("SFBAudioEngine", "MIT License · github.com/sbooth/SFBAudioEngine · pinned 0.15.0")
                            licenseRow("FLAC, Ogg, Vorbis, Opus, Speex, WavPack, Monkey's Audio, TTA, Musepack, mpg123, libsndfile, LAME, TagLib, dumb, Shorten", "Used transitively by SFBAudioEngine under their respective open-source licenses. Several libraries are LGPL-licensed; Horizon links the binary frameworks supplied by SFBAudioEngine's Swift Package.")
                            licenseRow("Apple frameworks", "AVFAudio, MediaPlayer, SwiftUI, SwiftData, Accelerate, CryptoKit, Network, CoreImage")
                        }
                    }

                    aboutSection(title: "Privacy") {
                        Text("No analytics, no accounts, no telemetry. The optional Wi-Fi upload server runs only on your local network with a PIN. LRCLIB requests send only the track title, artist, album, and duration when you search for lyrics. See the PrivacyInfo.xcprivacy manifest in the app bundle.")
                            .font(HorizonTypography.callout.font)
                            .foregroundStyle(palette.textSecondary.color)
                            .lineSpacing(3)
                    }

                    aboutSection(title: "Known Limits") {
                        Text("iOS does not let an app set hardware volume or guarantee bit-perfect output through AVAudioEngine. DSD files and formats Core Audio cannot open are decoded once to FLAC in the app. The Wi-Fi server stops when the app is suspended. Widgets, Live Activities, SMB/WebDAV, and cloud sync are not included in this free-certificate build.")
                            .font(HorizonTypography.callout.font)
                            .foregroundStyle(palette.textSecondary.color)
                            .lineSpacing(3)
                    }
                }
                .padding(HorizonSpacing.x4)
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func aboutSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
            HorizonSectionHeader(title: title)
            content()
        }
        .padding(HorizonSpacing.x4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).fill(palette.surface.color))
        .overlay(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
    }

    private func licenseRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(HorizonTypography.callout.font.weight(.semibold))
                .foregroundStyle(palette.textPrimary.color)
            Text(detail)
                .font(HorizonTypography.footnote.font)
                .foregroundStyle(palette.textSecondary.color)
                .lineSpacing(2)
        }
    }
}
