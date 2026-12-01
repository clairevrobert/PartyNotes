import Foundation
import BACKit
import AnalysisKit

/// Weight and sex. Lives only at users/{uid}/private/profile. Never log or print.
struct Profile {
    var weightLbs: Double
    var sex: Sex
}

extension Sex {
    var firestoreValue: String { self == .male ? "male" : "female" }
    init?(firestoreValue: String) {
        switch firestoreValue {
        case "male": self = .male
        case "female": self = .female
        default: return nil
        }
    }
}

// GramsBasis and DrinkFlag live in AnalysisKit (same cases and raw values as before).

/// One logged drink (docs/CONTRACTS.md section 3, users/{uid}/nights/{id}/drinks/{id}).
struct LoggedDrink: Identifiable, Equatable {
    let id: String
    var time: Date
    var name: String
    var drinkType: String
    var sizeMl: Double?
    var abvPercent: Double?
    var grams: Double
    var gramsBasis: GramsBasis
    var flag: DrinkFlag
}

struct SystemClock: Clock {
    var now: Date { Date() }
}
