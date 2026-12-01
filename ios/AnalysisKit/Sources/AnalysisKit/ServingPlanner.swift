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
    /// Confirmed by Claire on Dec 1, 2026 (docs/DECISIONS.md). Strictly above this asks shots/glasses.
    public static let multiServeMinMl = 200.0
    public static let shotMl = 44.36
    public static let glassMl = 147.87
    public static let mlPerFlOz = 29.5735
}

/// Plain, fixed-constant rules from CONTRACTS section 2 "Containers and servings".
/// The model reports what it sees; this code decides what to ask.
public enum ServingPlanner {
    public static func question(for drink: IdentifiedDrink) -> ServingQuestion {
        if drink.containerType == .pack { return .packCount(prefill: drink.packCount) }
        if drink.sizeMl > ServingRules.multiServeMinMl {
            if drink.drinkType == .spirit { return .shotsOrGlasses(.shot) }
            if drink.drinkType == .wine { return .shotsOrGlasses(.glass) }
        }
        return .wholeContainer
    }

    /// Volume drunk in mL, or nil when the answer does not fit the question (nothing is logged).
    public static func volumeDrunkMl(for drink: IdentifiedDrink, answer: ServingAnswer) -> Double? {
        let size = drink.sizeMl
        let custom: Double? = {
            switch answer {
            case .customMl(let ml): return ml
            case .customFlOz(let oz): return oz * ServingRules.mlPerFlOz
            default: return nil
            }
        }()
        if let c = custom, !(c.isFinite && c > 0) { return nil }

        switch question(for: drink) {
        case .packCount:
            if case .containers(let n) = answer, n >= 1 { return Double(n) * size }
            return custom
        case .shotsOrGlasses(let kind):
            if case .servings(let n) = answer, n.isFinite, n > 0 {
                return n * (kind == .shot ? ServingRules.shotMl : ServingRules.glassMl)
            }
            return custom
        case .wholeContainer:
            switch answer {
            case .wholeContainer: return size
            case .fractionOfContainer(let f): return (f.isFinite && f > 0 && f <= 1) ? f * size : nil
            default:
                guard let c = custom, c <= size else { return nil }   // lowering only
                return c
            }
        }
    }
}
