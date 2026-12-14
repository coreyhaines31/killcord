import Foundation
import XCTest

final class AlertAmountDraftTests: XCTestCase {
    func testTypingDoesNotChangeTheSavedAlert() {
        var draft = AlertAmountDraft(value: 50)
        draft.edit("1")
        XCTAssertEqual(draft.saved, 50)
        draft.edit("125")
        XCTAssertTrue(draft.commit())
        XCTAssertEqual(draft.saved, 125)
        XCTAssertTrue(draft.didSave)
    }

    func testInvalidInputRetainsThePreviousAlert() {
        var draft = AlertAmountDraft(value: 50)
        for input in ["abc", "-5", "0", "1.2.3"] {
            draft.edit(input)
            XCTAssertFalse(draft.commit())
            XCTAssertTrue(draft.invalid)
            XCTAssertEqual(draft.saved, 50)
        }
        draft.edit("12.50")
        XCTAssertTrue(draft.commit())
        XCTAssertFalse(draft.invalid)
        XCTAssertEqual(draft.saved, Decimal(string: "12.5"))
    }

    func testClearingOnlyDisablesTheAlertWhenCommitted() {
        var draft = AlertAmountDraft(value: 50)
        draft.edit("")
        XCTAssertEqual(draft.saved, 50)
        XCTAssertTrue(draft.commit())
        XCTAssertNil(draft.saved)
    }
}
