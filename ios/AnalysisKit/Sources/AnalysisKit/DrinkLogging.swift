import Foundation
import BACKit

public enum LogPlan: Equatable {
    case ready(DrinkDraft)                                   // unsure: one standard drink, editable
    case needsAnswer(ServingQuestion, IdentifiedDrink)       // nothing is logged yet
    case wholeByDefault(IdentifiedDrink, DrinkDraft)         // default draft; user may lower it
}

/// Turns an analysis into a drink to log (CONTRACTS section 2, "How the app turns the
/// response into a logged drink"). Grams always come from BACKit.grams.
public enum DrinkLogging {
    public static func unsureDraft() -> DrinkDraft {
        DrinkDraft(name: "Standard drink", drinkType: DrinkType.other.rawValue, sizeMl: nil, abvPercent: nil,
                   grams: BACKit.standardDrinkGrams, gramsBasis: .standardDefault, flag: .unsure)
    }

    public static func plan(_ result: AnalysisResult) -> LogPlan {
        switch result {
        case .unsure:
            return .ready(unsureDraft())
        case .identified(let drink):
            let question = ServingPlanner.question(for: drink)
            if question == .wholeContainer, let whole = draft(drink, answer: .wholeContainer) {
                return .wholeByDefault(drink, whole)
            }
            return .needsAnswer(question, drink)
        }
    }

    /// The drink to log for an answer, or nil if the answer is not valid (log nothing).
    public static func draft(_ drink: IdentifiedDrink, answer: ServingAnswer) -> DrinkDraft? {
        guard let volume = ServingPlanner.volumeDrunkMl(for: drink, answer: answer) else { return nil }
        return DrinkDraft(name: drink.displayName, drinkType: drink.drinkType.rawValue,
                          sizeMl: volume, abvPercent: drink.abvPercent,
                          grams: BACKit.grams(sizeMl: volume, abvPercent: drink.abvPercent),
                          gramsBasis: .ai, flag: drink.confidence == .low ? .lowConfidence : .none)
    }

    /// User edit of name, size, or ABV: recompute grams, basis "user", flag "none".
    /// Returns nil if size or ABV is missing or invalid. A blank name keeps the old one.
    public static func correct(_ draft: DrinkDraft, name: String, sizeMl: Double?,
                               abvPercent: Double?) -> DrinkDraft? {
        guard let size = sizeMl, size.isFinite, size > 0,
              let abv = abvPercent, abv.isFinite, abv >= 0, abv <= 95 else { return nil }
        var out = draft
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { out.name = trimmed }
        out.sizeMl = size
        out.abvPercent = abv
        out.grams = BACKit.grams(sizeMl: size, abvPercent: abv)
        out.gramsBasis = .user
        out.flag = .none
        return out
    }
}
