import Foundation

/// Onboarding input rules (docs/CONTRACTS.md section 0): any positive number is
/// accepted; non-numbers, zero and negatives are rejected. No weight limits.
public enum ProfileInput {
    public static func parseWeightLbs(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.allSatisfy({ $0.isNumber || $0 == "." }),   // rejects "nan", "inf", "-5", "12abc"
              let value = Double(trimmed),
              value.isFinite, value > 0 else { return nil }
        return value
    }
}
