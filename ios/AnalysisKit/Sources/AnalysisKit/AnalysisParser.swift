import Foundation

/// Validates a saved or live response against docs/CONTRACTS.md section 2.
/// Never crashes: anything unparseable, missing, wrongly typed, or out of range
/// becomes `.unsure`, which the app logs as one standard drink (14 g).
public enum AnalysisParser {
    // Contract: 1 <= sizeMl <= 2000, 0 <= abvPercent <= 95 (ABV 0 = non-alcoholic).
    static let sizeRange = 1.0...2000.0
    static let abvRange = 0.0...95.0
    static let packCountRange = 1...100

    public static func parse(_ data: Data) -> AnalysisResult {
        guard let any = try? JSONSerialization.jsonObject(with: data, options: []) else {
            return .unsure(.malformedJSON)
        }
        guard let obj = any as? [String: Any] else { return .unsure(.notAnObject) }

        guard let status = obj["status"] as? String, status == "identified" || status == "unsure" else {
            return .unsure(.invalidField("status"))
        }
        if status == "unsure" { return .unsure(.statusUnsure) }

        guard let drinkType = enumValue(DrinkType.self, obj["drinkType"]) else { return .unsure(.invalidField("drinkType")) }
        guard let containerType = enumValue(ContainerType.self, obj["containerType"]) else { return .unsure(.invalidField("containerType")) }
        guard let confidence = enumValue(Confidence.self, obj["confidence"]) else { return .unsure(.invalidField("confidence")) }
        guard let size = number(obj["sizeMl"]) else { return .unsure(.invalidField("sizeMl")) }
        guard let abv = number(obj["abvPercent"]) else { return .unsure(.invalidField("abvPercent")) }
        guard sizeRange.contains(size) else { return .unsure(.outOfRange("sizeMl")) }
        guard abvRange.contains(abv) else { return .unsure(.outOfRange("abvPercent")) }

        return .identified(IdentifiedDrink(
            brand: obj["brand"] as? String,
            productName: obj["productName"] as? String,
            drinkType: drinkType, sizeMl: size, abvPercent: abv,
            containerType: containerType, packCount: packCount(obj["packCount"]),
            confidence: confidence, sources: sources(obj["sources"]),
            notes: obj["notes"] as? String))
    }

    private static func enumValue<E: RawRepresentable>(_ type: E.Type, _ v: Any?) -> E? where E.RawValue == String {
        (v as? String).flatMap(E.init(rawValue:))
    }

    /// A finite JSON number. Booleans and strings are rejected.
    private static func number(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }

    /// Detail only: a bad count means "no prefill", not "unsure".
    private static func packCount(_ v: Any?) -> Int? {
        guard let d = number(v), d == d.rounded(), let i = Int(exactly: d), packCountRange.contains(i) else { return nil }
        return i
    }

    private static func sources(_ v: Any?) -> [AnalysisSource] {
        guard let list = v as? [Any] else { return [] }
        return list.compactMap { item in
            guard let o = item as? [String: Any], let field = o["field"] as? String,
                  let kind = enumValue(SourceKind.self, o["kind"]) else { return nil }
            return AnalysisSource(field: field, kind: kind, url: o["url"] as? String)
        }
    }
}
