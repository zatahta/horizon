import SwiftUI
import XCTest
@testable import Horizon

final class HorizonAppearanceTests: XCTestCase {
    func testSystemAppearanceFollowsSystemColorScheme() {
        XCTAssertEqual(HorizonAppearance.system.palette(for: .light), .light)
        XCTAssertEqual(HorizonAppearance.system.palette(for: .dark), .dark)
    }

    func testExplicitAppearanceIgnoresSystemColorScheme() {
        XCTAssertEqual(HorizonAppearance.light.palette(for: .dark), .light)
        XCTAssertEqual(HorizonAppearance.dark.palette(for: .light), .dark)
        XCTAssertEqual(HorizonAppearance.oled.palette(for: .light), .oled)
    }

    func testPreferredColorSchemes() {
        XCTAssertNil(HorizonAppearance.system.colorScheme)
        XCTAssertEqual(HorizonAppearance.light.colorScheme, .light)
        XCTAssertEqual(HorizonAppearance.dark.colorScheme, .dark)
        XCTAssertEqual(HorizonAppearance.oled.colorScheme, .dark)
    }
}
