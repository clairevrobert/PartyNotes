import Foundation

// Allowed values and shapes from docs/CONTRACTS.md section 2.

public enum DrinkType: String, CaseIterable {
    case beer, wine, spirit, cocktail, seltzer
    case readyToDrink = "ready_to_drink"
    case other, unknown
}

public enum ContainerType: String, CaseIterable {
    case can, bottle, carton, pack
    case draftOrGlass = "draft_or_glass"
    case other, unknown
}

public enum Confidence: String, CaseIterable { case high, medium, low }

public enum SourceKind: String, CaseIterable {
    case visibleOnPackage = "visible_on_package"
    case manufacturer, retailer
    case otherWeb = "other_web"
    case estimate
}

public struct AnalysisSource: Equatable {
    public let field: String
    public let kind: SourceKind
    public let url: String?
    public init(field: String, kind: SourceKind, url: String?) {
        self.field = field; self.kind = kind; self.url = url
    }
}

/// A response that passed every contract check and can be used to log a drink.
public struct IdentifiedDrink: Equatable {
    public let brand: String?
    public let productName: String?
    public let drinkType: DrinkType
    public let sizeMl: Double          // ONE container, as printed on the label
    public let abvPercent: Double
    public let containerType: ContainerType
    public let packCount: Int?
    public let confidence: Confidence
    public let sources: [AnalysisSource]
    public let notes: String?

    public init(brand: String?, productName: String?, drinkType: DrinkType, sizeMl: Double,
                abvPercent: Double, containerType: ContainerType, packCount: Int?,
                confidence: Confidence, sources: [AnalysisSource] = [], notes: String? = nil) {
        self.brand = brand; self.productName = productName; self.drinkType = drinkType
        self.sizeMl = sizeMl; self.abvPercent = abvPercent; self.containerType = containerType
        self.packCount = packCount; self.confidence = confidence
        self.sources = sources; self.notes = notes
    }

    /// Name shown and stored with the drink.
    public var displayName: String {
        if let p = productName, !p.isEmpty { return p }
        if let b = brand, !b.isEmpty { return b }
        return "Drink"
    }
}

public enum UnsureReason: Equatable {
    case malformedJSON
    case notAnObject
    case statusUnsure
    case invalidField(String)     // missing, wrong type, or not an allowed value
    case outOfRange(String)       // sizeMl or abvPercent outside the plausible range
}

public enum AnalysisResult: Equatable {
    case identified(IdentifiedDrink)
    case unsure(UnsureReason)     // the app logs one standard drink (14 g)
}

public enum GramsBasis: String { case ai, standardDefault = "standard_default", user }
public enum DrinkFlag: String { case none, lowConfidence = "low_confidence", unsure }

/// A drink ready to be logged. `sizeMl` is the volume drunk.
public struct DrinkDraft: Equatable {
    public var name: String
    public var drinkType: String
    public var sizeMl: Double?
    public var abvPercent: Double?
    public var grams: Double
    public var gramsBasis: GramsBasis
    public var flag: DrinkFlag
    public init(name: String, drinkType: String, sizeMl: Double?, abvPercent: Double?,
                grams: Double, gramsBasis: GramsBasis, flag: DrinkFlag) {
        self.name = name; self.drinkType = drinkType; self.sizeMl = sizeMl
        self.abvPercent = abvPercent; self.grams = grams
        self.gramsBasis = gramsBasis; self.flag = flag
    }
}
