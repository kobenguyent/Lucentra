import XCTest
@testable import LucentraCore

final class EditHistoryTests: XCTestCase {
    func testUndoRedoJumpAndBranchTruncation() {
        var stack = EditHistoryStack(initial: .identity, initialLabel: "Original")
        XCTAssertFalse(stack.canUndo)
        XCTAssertFalse(stack.canRedo)

        var s1 = EditSettings(); s1.exposure = 0.5
        stack.record(s1, label: "Exposure", coalesceWindow: 0)

        var s2 = s1; s2.contrast = 1.3
        stack.record(s2, label: "Contrast", coalesceWindow: 0)

        XCTAssertTrue(stack.canUndo)
        XCTAssertEqual(stack.undoLabel, "Contrast")

        let afterUndo = stack.undo()
        XCTAssertEqual(afterUndo, s1)
        XCTAssertTrue(stack.canRedo)
        XCTAssertEqual(stack.redoLabel, "Contrast")

        // Recording a new branch clears redo history
        var s3 = s1; s3.saturation = 1.4
        stack.record(s3, label: "Saturation", coalesceWindow: 0)
        XCTAssertFalse(stack.canRedo)
        XCTAssertEqual(stack.entries.count, 3)

        // Jump directly to index 0
        let jumped = stack.jump(to: 0)
        XCTAssertEqual(jumped, .identity)
        XCTAssertTrue(stack.canRedo)
    }

    func testCoalescingSameLabelWithinWindow() {
        var stack = EditHistoryStack()
        var s1 = EditSettings(); s1.exposure = 0.2
        stack.record(s1, label: "Adjust Exposure", coalesceWindow: 2.0)
        var s2 = EditSettings(); s2.exposure = 0.8
        stack.record(s2, label: "Adjust Exposure", coalesceWindow: 2.0)

        XCTAssertEqual(stack.entries.count, 2)
        XCTAssertEqual(stack.current.exposure, 0.8, accuracy: 0.001)
    }
}
