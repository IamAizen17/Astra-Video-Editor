import XCTest
@testable import AstraEditor

final class TimelineKeyframeEditingTests: XCTestCase {
    func testLocalAndCompositionFrameConversionIsSaturating() {
        XCTAssertEqual(TimelineKeyframeEditing.compositionFrame(localFrame: 12, layerStartFrame: 90), 102)
        XCTAssertEqual(TimelineKeyframeEditing.localFrame(compositionFrame: 102, layerStartFrame: 90), 12)
        XCTAssertEqual(TimelineKeyframeEditing.localFrame(compositionFrame: 20, layerStartFrame: 90), 0)
        XCTAssertEqual(TimelineKeyframeEditing.compositionFrame(localFrame: Int.max, layerStartFrame: 1), Int.max)
        XCTAssertEqual(TimelineKeyframeEditing.localFrame(compositionFrame: Int.max, layerStartFrame: Int.min), Int.max)
    }

    func testCanonicalizationPrefersExplicitlySelectedDuplicateDeterministically() {
        let first = TimelineKeyframe(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            frame: 12,
            property: "opacity",
            values: [20]
        )
        let second = TimelineKeyframe(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            frame: 12,
            property: "opacity",
            values: [80]
        )

        let result = TimelineKeyframeEditing.canonicalized([first, second], preferring: [second.id])

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.id, second.id)
        XCTAssertEqual(result.first?.values, [80])
    }

    func testMovePreservesTemporalBezierMetadata() {
        var first = TimelineKeyframe(frame: 4, property: "opacity", values: [10])
        first.setEase(dimension: 0, incomingSpeed: 2.5, incomingInfluence: 0.22)
        first.setEase(dimension: 0, outgoingSpeed: 7.5, outgoingInfluence: 0.41)
        var second = TimelineKeyframe(frame: 20, property: "opacity", values: [90])
        second.setEase(dimension: 0, incomingSpeed: 3.5, incomingInfluence: 0.31)

        let result = TimelineKeyframeEditing.moving([first, second], ids: [first.id], by: 6)
        let moved = result.first { $0.id == first.id }

        XCTAssertEqual(moved?.frame, 10)
        XCTAssertEqual(moved?.easeInSpeed, first.easeInSpeed)
        XCTAssertEqual(moved?.easeInInfluence, first.easeInInfluence)
        XCTAssertEqual(moved?.easeOutSpeed, first.easeOutSpeed)
        XCTAssertEqual(moved?.easeOutInfluence, first.easeOutInfluence)
        XCTAssertEqual(result.first { $0.id == second.id }?.frame, second.frame)
    }

    func testMovePreservesSpatialTangentsAndBezierMode() {
        let first = TimelineKeyframe(
            frame: 0,
            property: "position",
            values: [0, 0],
            spatialOutTangent: [4, 8],
            spatialBezierMode: .independent
        )
        let second = TimelineKeyframe(
            frame: 30,
            property: "position",
            values: [100, 50],
            spatialInTangent: [-6, -3],
            spatialBezierMode: .independent
        )

        let result = TimelineKeyframeEditing.moving([first, second], ids: [first.id], by: 5)
        let moved = result.first { $0.id == first.id }

        XCTAssertEqual(moved?.frame, 5)
        XCTAssertEqual(moved?.spatialOutTangent, first.spatialOutTangent)
        XCTAssertEqual(moved?.spatialBezierMode, first.spatialBezierMode)
        XCTAssertEqual(result.first { $0.id == second.id }?.spatialInTangent, second.spatialInTangent)
    }

    func testMoveAvoidsOccupiedFrameWithoutChangingGroupSpacing() {
        let first = TimelineKeyframe(frame: 0, property: "opacity", values: [0])
        let second = TimelineKeyframe(frame: 10, property: "opacity", values: [10])
        let stationary = TimelineKeyframe(frame: 5, property: "opacity", values: [5])

        let result = TimelineKeyframeEditing.moving(
            [first, second, stationary],
            ids: [first.id, second.id],
            by: 5
        )

        XCTAssertEqual(result.first { $0.id == first.id }?.frame, 6)
        XCTAssertEqual(result.first { $0.id == second.id }?.frame, 16)
        XCTAssertEqual(result.first { $0.id == stationary.id }?.frame, 5)
    }
}
