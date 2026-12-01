import Foundation

public enum ServingKind: Equatable { case shot, glass }

public enum ServingQuestion: Equatable {
    case packCount(prefill: Int?)        // always ask; user must confirm
    case shotsOrGlasses(ServingKind)     // spirit or wine above multiServeMinMl
    case wholeContainer                  // log it all; user may lower it
}

public enum ServingAnswer: Equatable {
    case wholeContainer
    case fractionOfContainer(Double)     // for example 0.5
    case containers(Int)                 // packs: how many were drunk
    case servings(Double)                // shots or glasses
    case customMl(Double)
    case customFlOz(Double)
}

public enum ServingRules {
    /// PENDING CLAIRE: proposed by an agent, not confirmed (docs/DECISIONS.md, Nov 30).
    public static let multiServeMinMl = 200.0
    public static let shotMl = 44.36
    public static let glassMl = 147.87
    public static let mlPerFlOz = 29.5735
}

public enum ServingPlanner {
    // SKELETON: not implemented yet.
    public static func question(for drink: IdentifiedDrink) -> ServingQuestion { .wholeContainer }
    public static func volumeDrunkMl(for drink: IdentifiedDrink, answer: ServingAnswer) -> Double? { nil }
}
