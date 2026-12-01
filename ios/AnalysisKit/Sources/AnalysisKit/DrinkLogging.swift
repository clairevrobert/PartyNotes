import Foundation
import BACKit

public enum LogPlan: Equatable {
    case ready(DrinkDraft)                                   // unsure: one standard drink, editable
    case needsAnswer(ServingQuestion, IdentifiedDrink)       // nothing is logged yet
    case wholeByDefault(IdentifiedDrink, DrinkDraft)         // default draft; user may lower it
}

public enum DrinkLogging {
    // SKELETON: not implemented yet.
    public static func unsureDraft() -> DrinkDraft {
        DrinkDraft(name: "", drinkType: "", sizeMl: nil, abvPercent: nil, grams: -1,
                   gramsBasis: .ai, flag: .none)
    }
    public static func plan(_ result: AnalysisResult) -> LogPlan { .ready(unsureDraft()) }
    public static func draft(_ drink: IdentifiedDrink, answer: ServingAnswer) -> DrinkDraft? { nil }
    public static func correct(_ draft: DrinkDraft, name: String, sizeMl: Double?,
                               abvPercent: Double?) -> DrinkDraft? { nil }
}
