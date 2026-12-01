import Foundation
import XCTest
@testable import AnalysisKit

// Expected grams in these tests come only from testdata/bac/expected_values.md (A7)
// and the contract's literal constants, never from the code under test:
//   354.88 mL beer 5%        -> 14.0 g   (A7 row 1)
//   147.87 mL wine 12%       -> 14.0 g   (A7 row 2)
//   44.36 mL spirits 40%     -> 14.0 g   (A7 row 3)
//   354.88 mL beer 10%       -> 28.0 g   (A7 row 4)
//   0 mL, any ABV            -> 0 g      (A7 row 5)
// Tolerance for gram conversions: 0.05 g (expected_values.md).
let gramsTolerance = 0.05

/// A valid contract response; tests override single keys.
func responseJSON(_ overrides: [String: Any?] = [:], remove: [String] = []) -> Data {
    var d: [String: Any] = [
        "status": "identified", "drinkType": "beer", "brand": "Bud Light",
        "productName": "Bud Light", "sizeMl": 355, "abvPercent": 4.2,
        "containerType": "can", "packCount": NSNull(), "confidence": "high",
        "sources": [["field": "brand", "kind": "visible_on_package", "url": NSNull()]],
        "notes": "ok",
    ]
    for (k, v) in overrides { d[k] = v ?? NSNull() }
    for k in remove { d.removeValue(forKey: k) }
    return try! JSONSerialization.data(withJSONObject: d)
}

func drink(type: DrinkType = .beer, size: Double = 354.88, abv: Double = 5,
           container: ContainerType = .can, packCount: Int? = nil,
           confidence: Confidence = .high, name: String = "Test Drink") -> IdentifiedDrink {
    IdentifiedDrink(brand: name, productName: name, drinkType: type, sizeMl: size,
                    abvPercent: abv, containerType: container, packCount: packCount,
                    confidence: confidence)
}
