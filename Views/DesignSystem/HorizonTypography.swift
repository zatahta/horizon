import SwiftUI

struct HorizonTextStyle: Sendable {
    let font: Font
    let lineSpacing: CGFloat
}

enum HorizonTypography {
    static let largeTitle = HorizonTextStyle(
        font: .system(.largeTitle, design: .default, weight: .bold),
        lineSpacing: 2
    )
    static let title = HorizonTextStyle(
        font: .system(.title2, design: .default, weight: .semibold),
        lineSpacing: 2
    )
    static let headline = HorizonTextStyle(
        font: .system(.headline, design: .default, weight: .semibold),
        lineSpacing: 2
    )
    static let body = HorizonTextStyle(
        font: .system(.body, design: .default, weight: .regular),
        lineSpacing: 4
    )
    static let callout = HorizonTextStyle(
        font: .system(.callout, design: .default, weight: .regular),
        lineSpacing: 3
    )
    static let footnote = HorizonTextStyle(
        font: .system(.footnote, design: .default, weight: .regular),
        lineSpacing: 3
    )
    static let caption = HorizonTextStyle(
        font: .system(.caption, design: .default, weight: .regular),
        lineSpacing: 2
    )
    static let sectionLabel = HorizonTextStyle(
        font: .system(.caption, design: .default, weight: .semibold),
        lineSpacing: 2
    )

    static func number(_ style: Font.TextStyle = .body, weight: Font.Weight = .regular) -> Font {
        Font.system(style, design: .default, weight: weight).monospacedDigit()
    }
}

extension View {
    func horizonTextStyle(_ style: HorizonTextStyle) -> some View {
        font(style.font).lineSpacing(style.lineSpacing)
    }
}
