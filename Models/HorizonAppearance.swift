import SwiftUI

enum HorizonStorageKeys {
    static let appearance = "horizon.appearance"
}

enum HorizonAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark
    case oled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return "System"
        case .light:
            return "Light"
        case .dark:
            return "Dark"
        case .oled:
            return "Pure Black"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark, .oled:
            return .dark
        }
    }

    func palette(for systemColorScheme: ColorScheme) -> HorizonPalette {
        switch self {
        case .light:
            return .light
        case .dark:
            return .dark
        case .oled:
            return .oled
        case .system:
            return systemColorScheme == .dark ? .dark : .light
        }
    }
}
