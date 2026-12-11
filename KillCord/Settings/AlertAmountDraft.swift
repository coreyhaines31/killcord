import Foundation
import KillCordCore

struct AlertAmountDraft {
    var text: String
    private(set) var saved: Decimal?
    private(set) var invalid = false
    private(set) var didSave = false

    init(value: Decimal?) {
        saved = value
        text = value.map { NSDecimalNumber(decimal: $0).stringValue } ?? ""
    }

    mutating func edit(_ text: String) {
        self.text = text
        invalid = false
        didSave = false
    }

    mutating func commit() -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        let amount = trimmed.isEmpty ? nil : Money.decimal(trimmed)
        guard trimmed.isEmpty || amount.map({ $0 > 0 }) == true else {
            invalid = true
            didSave = false
            return false
        }
        didSave = saved != amount
        saved = amount
        invalid = false
        return true
    }
}
