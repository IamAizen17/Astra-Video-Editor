import XCTest
@testable import AstraEditor

final class AstraTrackpadSnappingTests: XCTestCase {
    func testSnappingRoundsToNearestStep() {
        XCTAssertEqual(AstraTrackpadSnapping.value(12.4, step: 5, enabled: true), 10)
        XCTAssertEqual(AstraTrackpadSnapping.value(12.6, step: 5, enabled: true), 15)
        XCTAssertEqual(AstraTrackpadSnapping.value(-12.6, step: 5, enabled: true), -15)
    }

    func testDisabledSnappingPreservesContinuousValue() {
        XCTAssertEqual(AstraTrackpadSnapping.value(12.6, step: 5, enabled: false), 12.6)
    }

    func testInvalidStepAndNonFiniteValuesAreNotSnapped() {
        XCTAssertEqual(AstraTrackpadSnapping.value(12.6, step: 0, enabled: true), 12.6)
        XCTAssertEqual(AstraTrackpadSnapping.value(12.6, step: .nan, enabled: true), 12.6)
        XCTAssertTrue(AstraTrackpadSnapping.value(.infinity, step: 5, enabled: true).isInfinite)
    }
}
