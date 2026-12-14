import SwiftUI

enum HorizonTab: String, CaseIterable, Identifiable {
    case tracks
    case playlists
    case albums
    case importer
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tracks: return "Tracks"
        case .playlists: return "Playlist"
        case .albums: return "Album"
        case .importer: return "Import"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .tracks: return "music.note"
        case .playlists: return "text.line.first.and.arrowtriangle.forward"
        case .albums: return "square.stack"
        case .importer: return "plus.circle"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: HorizonTab
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        HStack(spacing: 2) {
            ForEach(HorizonTab.allCases) { tab in
                let selected = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 17, weight: selected ? .semibold : .medium))
                            .symbolRenderingMode(.hierarchical)
                        Text(tab.title)
                            .font(HorizonTypography.caption.font.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? palette.accentText.color : palette.textSecondary.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                            .fill(selected ? palette.accentFill.color.opacity(0.12) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
        )
    }
}
