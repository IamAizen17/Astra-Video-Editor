import XCTest
@testable import AstraEditor

final class TimelinePanelInteractionTests: XCTestCase {
    func testPrimarySelectionPrefersExplicitSelectedPrimary() {
        let first = UUID()
        let second = UUID()
        let third = UUID()

        XCTAssertEqual(
            TimelineLayerSelection.primarySelection(
                layerIDs: [first, second, third],
                selectedIDs: [first, second],
                preferredID: second
            ),
            second
        )
    }

    func testPrimarySelectionUsesTimelineOrderInsteadOfSetIterationOrder() {
        let first = UUID()
        let second = UUID()
        let third = UUID()
        let selected: Set<UUID> = [third, first, second]

        for _ in 0..<20 {
            XCTAssertEqual(
                TimelineLayerSelection.primarySelection(
                    layerIDs: [second, first, third],
                    selectedIDs: selected
                ),
                second
            )
        }
    }

    func testPrimarySelectionReturnsNilForEmptyOrStaleSelection() {
        let first = UUID()
        let second = UUID()

        XCTAssertNil(
            TimelineLayerSelection.primarySelection(
                layerIDs: [first, second],
                selectedIDs: []
            )
        )
        XCTAssertNil(
            TimelineLayerSelection.primarySelection(
                layerIDs: [first, second],
                selectedIDs: [UUID()]
            )
        )
    }

    func testRangeSelectionClampsIndicesAndPreservesExistingSelection() {
        let first = UUID()
        let second = UUID()
        let third = UUID()
        let existing = UUID()

        XCTAssertEqual(
            TimelineLayerSelection.rangeSelection(
                layerIDs: [first, second, third],
                anchorIndex: -4,
                targetIndex: 20,
                adding: [existing]
            ),
            [first, second, third, existing]
        )
    }
}
