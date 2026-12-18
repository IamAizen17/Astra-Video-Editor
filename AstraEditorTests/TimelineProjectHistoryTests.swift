import XCTest
@testable import AstraEditor

final class TimelineProjectHistoryTests: XCTestCase {
    func testTransactionUndoAndRedoRestoreCompleteProjectSnapshots() {
        let before = EditorProject.make(name: "Before edit")
        var after = before
        after.name = "After edit"
        after.modifiedAt = before.modifiedAt.addingTimeInterval(1)

        var history = TimelineProjectHistory()
        history.recordTransaction(before: before, after: after)

        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.undo(current: after), before)
        XCTAssertFalse(history.canUndo)
        XCTAssertTrue(history.canRedo)
        XCTAssertEqual(history.redo(current: before), after)
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
    }

    func testNoOpTransactionDoesNotCreateUndoEntry() {
        let project = EditorProject.make(name: "Unchanged")
        var history = TimelineProjectHistory()

        history.recordTransaction(before: project, after: project)

        XCTAssertFalse(history.canUndo)
        XCTAssertFalse(history.canRedo)
    }

    func testRecordingNewEditAfterUndoClearsRedoHistory() {
        let initial = EditorProject.make(name: "Initial")
        var firstEdit = initial
        firstEdit.name = "First edit"
        var secondEdit = firstEdit
        secondEdit.name = "Second edit"

        var history = TimelineProjectHistory()
        history.recordTransaction(before: initial, after: firstEdit)
        XCTAssertEqual(history.undo(current: firstEdit), initial)

        history.recordTransaction(before: initial, after: secondEdit)

        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)
        XCTAssertEqual(history.undo(current: secondEdit), initial)
    }
}
