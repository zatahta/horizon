import SwiftUI

struct RootView: View {
    @AppStorage(HorizonStorageKeys.appearance) private var appearanceRawValue = HorizonAppearance.system.rawValue
    @Environment(\.colorScheme) private var systemColorScheme

    private var appearance: HorizonAppearance {
        HorizonAppearance(rawValue: appearanceRawValue) ?? .system
    }

    private var palette: HorizonPalette {
        appearance.palette(for: systemColorScheme)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color
                    .ignoresSafeArea()

                EmptyLibraryView(palette: palette)
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Appearance", selection: $appearanceRawValue) {
                            ForEach(HorizonAppearance.allCases) { option in
                                Text(option.title).tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.system(size: 16, weight: .medium))
                            .accessibilityLabel("Appearance")
                    }
                }
            }
        }
        .tint(palette.accentText.color)
        .environment(\.horizonPalette, palette)
        .preferredColorScheme(appearance.colorScheme)
    }
}
