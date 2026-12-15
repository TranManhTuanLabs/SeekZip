import XCTest
@testable import SeekZipCore

final class EngineVersionTests: XCTestCase {
    // Banner shapes across 7-Zip releases, with and without "(z)".
    func testParseBanner() {
        XCTAssertEqual(
            EngineVersion.parseBanner("7-Zip (z) 26.06 (arm64) : Copyright (c) 1999-2026 Igor Pavlov"),
            "26.06")
        XCTAssertEqual(
            EngineVersion.parseBanner("7-Zip 26.06 (arm64) : Copyright (c) 1999-2026 Igor Pavlov"),
            "26.06")
        XCTAssertEqual(
            EngineVersion.parseBanner("7-Zip (z) 24.09 (arm64) : Copyright (c) 1999-2024 Igor Pavlov\n\nListing archive: demo.zip"),
            "24.09")
    }

    // No banner / no version number -> nil, never a guess.
    func testParseBannerRejectsNonBanner() {
        XCTAssertNil(EngineVersion.parseBanner("hello world"))
        XCTAssertNil(EngineVersion.parseBanner("7-Zip"))
        XCTAssertNil(EngineVersion.parseBanner(""))
    }

    // Dotted-number comparison, including year rollover.
    func testIsNewer() {
        XCTAssertTrue(EngineVersion.isNewer("26.07", than: "26.06"))
        XCTAssertTrue(EngineVersion.isNewer("27.00", than: "26.99"))
        XCTAssertTrue(EngineVersion.isNewer("26.06.1", than: "26.06"))
        XCTAssertFalse(EngineVersion.isNewer("26.06", than: "26.06"))
        XCTAssertFalse(EngineVersion.isNewer("26.05", than: "26.06"))
        XCTAssertFalse(EngineVersion.isNewer("26.06", than: "26.06.1"))
    }
}
