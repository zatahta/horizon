import XCTest
@testable import Horizon

final class AutoEQParserTests: XCTestCase {
    func testGraphicEQParserMapsToTenBands() {
        let text = "GraphicEQ: 31 -2.5; 62 0.0; 125 1.5; 250 2.0; 500 0.0; 1000 -1.0; 2000 1.0; 4000 3.0; 8000 4.0; 16000 5.0"
        let preset = AutoEQParser.parse(text)
        XCTAssertNotNil(preset)
        XCTAssertEqual(preset?.gains.count, 10)
        XCTAssertEqual(preset?.gains[0] ?? 0, -2.5, accuracy: 0.001)
        XCTAssertEqual(preset?.gains[9] ?? 0, 5.0, accuracy: 0.001)
    }

    func testParametricEQParserMapsNearestBand() {
        let text = """
        Preamp: -4.0 dB
        Filter 1: ON PK Fc 105 Gain 3.0 Q 1.41
        Filter 2: ON PK Fc 4100 Gain -2.0 Q 2.0
        """
        let preset = AutoEQParser.parse(text)
        XCTAssertNotNil(preset)
        XCTAssertEqual(preset?.gains.count, 10)
        let gains = preset?.gains ?? []
        XCTAssertEqual(gains[2], 3.0, accuracy: 0.001)
        XCTAssertEqual(gains[7], -2.0, accuracy: 0.001)
    }

    func testPresetNormalizationClampsValues() {
        let preset = EQPreset(name: "Hot", gains: [-30, 0, 0, 0, 0, 0, 0, 0, 0, 30], preamp: 99).normalized()
        XCTAssertEqual(preset.gains.first, -12)
        XCTAssertEqual(preset.gains.last, 12)
        XCTAssertEqual(preset.preamp, 12)
    }

    func testInvalidTextReturnsNil() {
        XCTAssertNil(AutoEQParser.parse("hello world"))
    }
}
