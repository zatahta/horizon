import SwiftUI

struct HorizonPalette: Equatable, Sendable {
    let canvas: HorizonColorValue
    let surface: HorizonColorValue
    let elevatedSurface: HorizonColorValue
    let textPrimary: HorizonColorValue
    let textSecondary: HorizonColorValue
    let textTertiary: HorizonColorValue
    let separator: HorizonColorValue
    let hairline: HorizonColorValue
    let accent: HorizonColorValue
    let accentText: HorizonColorValue
    let accentFill: HorizonColorValue
    let onAccent: HorizonColorValue
    let destructive: HorizonColorValue
}

extension HorizonPalette {
    static let light = HorizonPalette(
        canvas: HorizonColorValue(hex: 0xF2F2F7),
        surface: HorizonColorValue(hex: 0xFFFFFF),
        elevatedSurface: HorizonColorValue(hex: 0xFFFFFF),
        textPrimary: HorizonColorValue(hex: 0x111113),
        textSecondary: HorizonColorValue(hex: 0x5C5C63),
        textTertiary: HorizonColorValue(hex: 0x6B6B73),
        separator: HorizonColorValue(hex: 0x000000, alpha: 0.12),
        hairline: HorizonColorValue(hex: 0x000000, alpha: 0.08),
        accent: HorizonColorValue(hex: 0x22C55E),
        accentText: HorizonColorValue(hex: 0x166534),
        accentFill: HorizonColorValue(hex: 0x22C55E),
        onAccent: HorizonColorValue(hex: 0x04150A),
        destructive: HorizonColorValue(hex: 0xB42318)
    )

    static let dark = HorizonPalette(
        canvas: HorizonColorValue(hex: 0x111113),
        surface: HorizonColorValue(hex: 0x1C1C1F),
        elevatedSurface: HorizonColorValue(hex: 0x242428),
        textPrimary: HorizonColorValue(hex: 0xF5F5F7),
        textSecondary: HorizonColorValue(hex: 0xA1A1A8),
        textTertiary: HorizonColorValue(hex: 0x8E8E96),
        separator: HorizonColorValue(hex: 0xFFFFFF, alpha: 0.12),
        hairline: HorizonColorValue(hex: 0xFFFFFF, alpha: 0.08),
        accent: HorizonColorValue(hex: 0x22C55E),
        accentText: HorizonColorValue(hex: 0x4ADE80),
        accentFill: HorizonColorValue(hex: 0x22C55E),
        onAccent: HorizonColorValue(hex: 0x04150A),
        destructive: HorizonColorValue(hex: 0xFF6961)
    )

    static let oled = HorizonPalette(
        canvas: HorizonColorValue(hex: 0x000000),
        surface: HorizonColorValue(hex: 0x0C0C0E),
        elevatedSurface: HorizonColorValue(hex: 0x111113),
        textPrimary: HorizonColorValue(hex: 0xF5F5F7),
        textSecondary: HorizonColorValue(hex: 0xA1A1A8),
        textTertiary: HorizonColorValue(hex: 0x8E8E96),
        separator: HorizonColorValue(hex: 0xFFFFFF, alpha: 0.12),
        hairline: HorizonColorValue(hex: 0xFFFFFF, alpha: 0.08),
        accent: HorizonColorValue(hex: 0x22C55E),
        accentText: HorizonColorValue(hex: 0x4ADE80),
        accentFill: HorizonColorValue(hex: 0x22C55E),
        onAccent: HorizonColorValue(hex: 0x04150A),
        destructive: HorizonColorValue(hex: 0xFF6961)
    )
}

private struct HorizonPaletteEnvironmentKey: EnvironmentKey {
    static let defaultValue: HorizonPalette = .dark
}

extension EnvironmentValues {
    var horizonPalette: HorizonPalette {
        get { self[HorizonPaletteEnvironmentKey.self] }
        set { self[HorizonPaletteEnvironmentKey.self] = newValue }
    }
}
