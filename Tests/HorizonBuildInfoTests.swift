import XCTest
@testable import Horizon

final class HorizonBuildInfoTests: XCTestCase {
    func testParsesBundleInfo() {
        let info = HorizonBuildInfo(infoDictionary: [
            "CFBundleDisplayName": "Horizon",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "1",
            "CFBundleIdentifier": "com.example.horizon"
        ])

        XCTAssertEqual(info.displayName, "Horizon")
        XCTAssertEqual(info.version, "0.1.0")
        XCTAssertEqual(info.build, "1")
        XCTAssertEqual(info.bundleIdentifier, "com.example.horizon")
        XCTAssertEqual(info.versionSummary, "0.1.0 (1)")
    }

    func testFallsBackWhenKeysAreMissing() {
        let info = HorizonBuildInfo(infoDictionary: [
            "CFBundleName": "FallbackName"
        ])

        XCTAssertEqual(info.displayName, "FallbackName")
        XCTAssertEqual(info.version, "0.0.0")
        XCTAssertEqual(info.build, "0")
        XCTAssertEqual(info.bundleIdentifier, "unknown")
    }
}
