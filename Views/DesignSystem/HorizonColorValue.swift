import SwiftUI

struct HorizonColorValue: Equatable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(max(red, 0.0), 1.0)
        self.green = min(max(green, 0.0), 1.0)
        self.blue = min(max(blue, 0.0), 1.0)
        self.alpha = min(max(alpha, 0.0), 1.0)
    }

    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    func composited(over background: HorizonColorValue) -> HorizonColorValue {
        let backgroundAlpha = background.alpha
        let resultAlpha = alpha + backgroundAlpha * (1.0 - alpha)
        guard resultAlpha > 0 else {
            return HorizonColorValue(red: 0, green: 0, blue: 0, alpha: 0)
        }

        let red = (red * alpha + background.red * backgroundAlpha * (1.0 - alpha)) / resultAlpha
        let green = (green * alpha + background.green * backgroundAlpha * (1.0 - alpha)) / resultAlpha
        let blue = (blue * alpha + background.blue * backgroundAlpha * (1.0 - alpha)) / resultAlpha
        return HorizonColorValue(red: red, green: green, blue: blue, alpha: resultAlpha)
    }

    func contrastRatio(against background: HorizonColorValue) -> Double {
        let opaqueWhite = HorizonColorValue(red: 1.0, green: 1.0, blue: 1.0)
        let resolvedBackground = background.alpha < 1.0
            ? background.composited(over: opaqueWhite)
            : background
        let resolvedForeground = alpha < 1.0
            ? composited(over: resolvedBackground)
            : self

        let first = resolvedForeground.relativeLuminance
        let second = resolvedBackground.relativeLuminance
        let lighter = max(first, second)
        let darker = min(first, second)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var relativeLuminance: Double {
        func linearized(_ component: Double) -> Double {
            if component <= 0.04045 {
                return component / 12.92
            }
            return pow((component + 0.055) / 1.055, 2.4)
        }

        return 0.2126 * linearized(red)
            + 0.7152 * linearized(green)
            + 0.0722 * linearized(blue)
    }
}
