import XCTest
@testable import Horizon

final class HorizonDesignSystemTests: XCTestCase {
    func testSpacingTokensFollowFourPointGrid() {
        for spacing in HorizonSpacing.all {
            XCTAssertEqual(spacing.truncatingRemainder(dividingBy: 4), 0, "Spacing \(spacing) must sit on the 4pt grid")
            XCTAssertGreaterThan(spacing, 0)
        }
    }

    func testRadiusTokensArePositiveAndOrdered() {
        XCTAssertEqual(HorizonRadius.all, HorizonRadius.all.sorted())
        XCTAssertTrue(HorizonRadius.all.allSatisfy { $0 > 0 })
    }

    func testConcentricRadiusRelationship() {
        XCTAssertEqual(HorizonLayout.innerRadius(outerRadius: 24, padding: 8), 16)
        XCTAssertEqual(HorizonLayout.outerRadius(innerRadius: 16, padding: 8), 24)
        XCTAssertEqual(HorizonLayout.innerRadius(outerRadius: 12, padding: 16), 0)
    }

    func testPalettesMeetWCAGAAForText() {
        let palettes: [(String, HorizonPalette)] = [
            ("light", .light),
            ("dark", .dark),
            ("oled", .oled)
        ]

        for (name, palette) in palettes {
            assertContrast(palette.textPrimary, against: palette.canvas, minimum: 4.5, label: "\(name) primary on canvas")
            assertContrast(palette.textPrimary, against: palette.surface, minimum: 4.5, label: "\(name) primary on surface")
            assertContrast(palette.textPrimary, against: palette.elevatedSurface, minimum: 4.5, label: "\(name) primary on elevated surface")
            assertContrast(palette.textSecondary, against: palette.canvas, minimum: 4.5, label: "\(name) secondary on canvas")
            assertContrast(palette.textSecondary, against: palette.surface, minimum: 4.5, label: "\(name) secondary on surface")
            assertContrast(palette.textSecondary, against: palette.elevatedSurface, minimum: 4.5, label: "\(name) secondary on elevated surface")
            assertContrast(palette.textTertiary, against: palette.canvas, minimum: 4.5, label: "\(name) tertiary on canvas")
            assertContrast(palette.textTertiary, against: palette.surface, minimum: 4.5, label: "\(name) tertiary on surface")
            assertContrast(palette.textTertiary, against: palette.elevatedSurface, minimum: 4.5, label: "\(name) tertiary on elevated surface")
            assertContrast(palette.accentText, against: palette.canvas, minimum: 4.5, label: "\(name) accent text on canvas")
            assertContrast(palette.accentText, against: palette.surface, minimum: 4.5, label: "\(name) accent text on surface")
            assertContrast(palette.onAccent, against: palette.accentFill, minimum: 4.5, label: "\(name) label on accent fill")
            assertContrast(palette.destructive, against: palette.surface, minimum: 4.5, label: "\(name) destructive on surface")
        }
    }

    func testOLEDUsesTrueBlackCanvasAndDarkSurfaces() {
        XCTAssertEqual(HorizonPalette.oled.canvas, HorizonColorValue(hex: 0x000000))
        XCTAssertEqual(HorizonPalette.oled.surface, HorizonColorValue(hex: 0x0C0C0E))
        XCTAssertEqual(HorizonPalette.oled.elevatedSurface, HorizonColorValue(hex: 0x111113))
    }

    func testBrandAccentIsEmeraldGreen() {
        XCTAssertEqual(HorizonPalette.light.accent, HorizonColorValue(hex: 0x22C55E))
        XCTAssertEqual(HorizonPalette.dark.accent, HorizonColorValue(hex: 0x22C55E))
        XCTAssertEqual(HorizonPalette.oled.accent, HorizonColorValue(hex: 0x22C55E))
    }

    private func assertContrast(
        _ foreground: HorizonColorValue,
        against background: HorizonColorValue,
        minimum: Double,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let ratio = foreground.contrastRatio(against: background)
        XCTAssertGreaterThanOrEqual(ratio, minimum, "\(label) contrast was \(ratio)", file: file, line: line)
    }
}
