import Foundation
import BACKit

// Check B scorer (docs/BRIEF.md "Check B rules"). Compares replay/*.json to labels.csv.
// Ground truth comes only from labels.csv. Grams use BACKit.grams, never a second formula.

public struct LabelRow: Equatable {
    public let photoId: String
    public let drinkType: String
    public let brand: String          // empty for unlabeled drinks
    public let sizeMl: Double
    public let abvPercent: Double
    public let packaged: Bool
    public let notes: String
}

public enum LabelsCSVError: Error, Equatable { case badHeader, badRow(Int) }

public enum LabelsCSV {
    static let header = ["photoId", "drinkType", "brand", "sizeMl", "abvPercent", "packaged", "notes"]

    public static func parse(_ text: String) throws -> [LabelRow] {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = lines.first, first.split(separator: ",", omittingEmptySubsequences: false).map(String.init) == header else {
            throw LabelsCSVError.badHeader
        }
        return try lines.dropFirst().enumerated().map { (i, line) in
            let c = line.split(separator: ",", maxSplits: 6, omittingEmptySubsequences: false).map(String.init)
            guard c.count == 7, let size = Double(c[3]), let abv = Double(c[4]), c[5] == "true" || c[5] == "false" else {
                throw LabelsCSVError.badRow(i + 2)
            }
            return LabelRow(photoId: c[0], drinkType: c[1], brand: c[2], sizeMl: size, abvPercent: abv,
                            packaged: c[5] == "true", notes: c[6])
        }
    }
}

public struct RowScore {
    public let label: LabelRow
    public let responseFound: Bool
    public let parsed: AnalysisResult?            // how the app would read the saved response
    public let modelType: String?
    public let modelBrand: String?
    public let modelSizeMl: Double?
    public let modelAbv: Double?
    public let typeOK: Bool
    public let brandOK: Bool?                     // nil when the label has no brand
    public let sizeOK: Bool                       // packaged only is pass/fail; unlabeled is report only
    public let abvOK: Bool                        // packaged only is pass/fail; unlabeled is report only
    public let labelGrams: Double
    public let modelGrams: Double?                // nil when size or ABV is missing
    public let appLoggedGrams: Double             // what the app would log for this response
    public let isMiss: Bool

    /// Grams-of-alcohol error: raw model size/ABV when both exist, else the 14 g the app would log.
    /// nil when there is no saved response, so a missing file never looks like a perfect score.
    public var gramsError: Double? { responseFound ? abs((modelGrams ?? appLoggedGrams) - labelGrams) : nil }
}

public enum CheckB {
    /// ASSUMPTION, pending Claire: a packaged size matches within 1 mL (label rounding, e.g. 25 fl oz = 739 or 740 mL).
    public static let packagedSizeToleranceMl = 1.0

    static func normalize(_ s: String?) -> String {
        (s ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public static func score(labels: [LabelRow], replayDir: URL) -> [RowScore] {
        labels.map { label in
            let labelGrams = BACKit.grams(sizeMl: label.sizeMl, abvPercent: label.abvPercent)
            let file = replayDir.appendingPathComponent("replay/\(label.photoId).json")
            guard let data = try? Data(contentsOf: file) else {
                return RowScore(label: label, responseFound: false, parsed: nil, modelType: nil, modelBrand: nil,
                                modelSizeMl: nil, modelAbv: nil, typeOK: false, brandOK: label.brand.isEmpty ? nil : false,
                                sizeOK: false, abvOK: false, labelGrams: labelGrams, modelGrams: nil,
                                appLoggedGrams: BACKit.standardDrinkGrams, isMiss: true)
            }
            let parsed = AnalysisParser.parse(data)
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let type = obj?["drinkType"] as? String
            let brand = obj?["brand"] as? String
            let size = (obj?["sizeMl"] as? NSNumber).map(\.doubleValue)
            let abv = (obj?["abvPercent"] as? NSNumber).map(\.doubleValue)
            var modelGrams: Double? = nil
            if let s = size, let a = abv { modelGrams = BACKit.grams(sizeMl: s, abvPercent: a) }
            var logged = BACKit.standardDrinkGrams
            if case .identified(let d) = parsed { logged = BACKit.grams(sizeMl: d.sizeMl, abvPercent: d.abvPercent) }

            let typeOK = type == label.drinkType
            let brandOK: Bool? = label.brand.isEmpty ? nil : normalize(brand) == normalize(label.brand)
            let sizeOK = size.map { abs($0 - label.sizeMl) <= packagedSizeToleranceMl } ?? false
            let abvOK = abv.map { $0 == label.abvPercent } ?? false     // exact: 5 and 5.0 are equal
            let isMiss: Bool
            if label.packaged {
                isMiss = !(typeOK && brandOK != false && sizeOK && abvOK)
            } else {
                isMiss = !typeOK       // unlabeled: size and ABV are reported, not pass/fail
            }
            return RowScore(label: label, responseFound: true, parsed: parsed, modelType: type, modelBrand: brand,
                            modelSizeMl: size, modelAbv: abv, typeOK: typeOK, brandOK: brandOK, sizeOK: sizeOK,
                            abvOK: abvOK, labelGrams: labelGrams, modelGrams: modelGrams,
                            appLoggedGrams: logged, isMiss: isMiss)
        }
    }

    private static func n(_ v: Double?) -> String { v.map { $0 == $0.rounded() ? String(Int($0)) : String(format: "%g", $0) } ?? "null" }

    private static func g(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "n/a" }

    public static func report(_ scores: [RowScore]) -> String {
        var out = ""
        func section(_ title: String, _ rows: [RowScore]) {
            let misses = rows.filter(\.isMiss)
            out += "## \(title): \(rows.count - misses.count) of \(rows.count) match, \(misses.count) miss\(misses.count == 1 ? "" : "es")\n\n"
            out += "| photo | type (model / label) | brand (model / label) | size mL (model / label) | ABV % (model / label) | label g | model g | grams error | result |\n"
            out += "|---|---|---|---|---|---|---|---|---|\n"
            for r in rows {
                let l = r.label
                let result = r.responseFound ? (r.isMiss ? "MISS" : "ok") : "NO REPLAY FILE"
                out += "| \(l.photoId) | \(r.modelType ?? "null") / \(l.drinkType) | \(r.modelBrand ?? "null") / \(l.brand.isEmpty ? "(none)" : l.brand) | \(n(r.modelSizeMl)) / \(n(l.sizeMl)) | \(n(r.modelAbv)) / \(n(l.abvPercent)) | \(String(format: "%.1f", r.labelGrams)) | \(r.modelGrams.map { String(format: "%.1f", $0) } ?? "n/a") | \(g(r.gramsError)) | \(result) |\n"
            }
            out += "\n"
            if misses.isEmpty { out += "Misses: none.\n\n"; return }
            out += "Misses:\n"
            for r in misses {
                var why: [String] = []
                if !r.responseFound { why.append("no saved response") }
                else {
                    if !r.typeOK { why.append("type \(r.modelType ?? "null") vs \(r.label.drinkType)") }
                    if r.label.packaged {
                        if r.brandOK == false { why.append("brand \(r.modelBrand ?? "null") vs \(r.label.brand)") }
                        if !r.sizeOK { why.append("size \(n(r.modelSizeMl)) vs \(n(r.label.sizeMl))") }
                        if !r.abvOK { why.append("ABV \(n(r.modelAbv)) vs \(n(r.label.abvPercent))") }
                    }
                    if case .unsure? = r.parsed { why.append("app would log one standard drink (14 g)") }
                }
                out += "- \(r.label.photoId): \(why.joined(separator: "; ")). Grams error \(g(r.gramsError)) g.\n"
            }
            out += "\n"
        }
        section("Packaged drinks", scores.filter { $0.label.packaged })
        section("Unlabeled drinks (draft, mixed, shot glass)", scores.filter { !$0.label.packaged })
        let unlabeledRows = scores.filter { !$0.label.packaged }
        out += "Unlabeled size and ABV are reported only, with no pass/fail (Claire's decision, Dec 1). "
        out += "For these drinks a miss means the type is wrong. Unlabeled grams errors: \(unlabeledRows.map { g($0.gramsError) }.joined(separator: ", ")) g.\n"
        return out
    }
}
