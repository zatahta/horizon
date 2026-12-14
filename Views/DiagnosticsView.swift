import SwiftUI

struct DiagnosticsView: View {
    @EnvironmentObject private var diagnostics: DiagnosticsLog
    @Environment(\.horizonPalette) private var palette
    @State private var shareItems: [Any]?
    @State private var message: String?

    var body: some View {
        ZStack {
            palette.canvas.color.ignoresSafeArea()
            if diagnostics.entries.isEmpty {
                HorizonEmptyState(
                    symbol: "doc.text.magnifyingglass",
                    title: "No diagnostics yet",
                    message: "Import and playback messages will be recorded here for sideload testing."
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: HorizonSpacing.x2) {
                        ForEach(diagnostics.entries.reversed()) { entry in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(entry.level.rawValue.uppercased())
                                        .font(HorizonTypography.sectionLabel.font)
                                        .tracking(0.6)
                                        .foregroundStyle(color(for: entry.level))
                                    Spacer()
                                    Text(HorizonFormat.timestamp(entry.date))
                                        .font(HorizonTypography.caption.font.monospacedDigit())
                                        .foregroundStyle(palette.textTertiary.color)
                                }
                                Text(entry.message)
                                    .font(HorizonTypography.footnote.font)
                                    .foregroundStyle(palette.textPrimary.color)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(HorizonSpacing.x3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).fill(palette.surface.color))
                            .overlay(RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous).strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline))
                        }
                    }
                    .padding(HorizonSpacing.x4)
                }
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        exportLog()
                    } label: {
                        Label("Share Log", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        diagnostics.clear()
                    } label: {
                        Label("Clear Log", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let message {
                Text(message)
                    .font(HorizonTypography.footnote.font)
                    .foregroundStyle(palette.textSecondary.color)
                    .padding(.horizontal, HorizonSpacing.x3)
                    .padding(.vertical, HorizonSpacing.x2)
                    .background(Capsule().fill(palette.surface.color))
                    .padding(.bottom, HorizonSpacing.x4)
            }
        }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            if let shareItems {
                ShareSheet(items: shareItems).presentationDetents([.medium, .large])
            }
        }
    }

    private func color(for level: DiagnosticEntry.Level) -> Color {
        switch level {
        case .info: return palette.textSecondary.color
        case .warning: return palette.accentText.color
        case .error: return palette.destructive.color
        }
    }

    private func exportLog() {
        do {
            let url = try diagnostics.exportURL()
            shareItems = [url]
        } catch {
            message = error.localizedDescription
        }
    }
}
