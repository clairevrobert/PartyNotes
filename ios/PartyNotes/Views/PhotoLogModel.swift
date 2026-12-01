import Foundation
import SwiftUI
import Combine
import AnalysisKit
import BACKit

/// State for the photo-to-drink flow. All decisions (which question, volume drunk, grams,
/// corrections) come from AnalysisKit; this class only holds what the user typed.
@MainActor
final class PhotoLogModel: ObservableObject {
    enum Stage: Equatable { case picking, analyzing, failed(String), review }
    enum LowerChoice: Hashable { case whole, half, custom }
    enum Unit: String, CaseIterable { case ml = "mL", flOz = "fl oz" }

    @Published private(set) var stage: Stage = .picking
    @Published private(set) var plan: LogPlan?
    /// The drink as answered, before any manual edit. Nil while a required question is open.
    @Published private(set) var draft: DrinkDraft?

    // Answers to the servings question
    @Published var packCount = 1 { didSet { recompute() } }
    @Published var servings = 1.0 { didSet { recompute() } }
    @Published var useCustomAmount = false { didSet { recompute() } }
    @Published var customAmountText = "" { didSet { recompute() } }
    @Published var customUnit: Unit = .ml { didSet { recompute() } }
    @Published var lowerChoice: LowerChoice = .whole { didSet { recompute() } }

    // Editable fields (volume drunk, ABV). Typing marks the drink as user-corrected.
    @Published var nameText = ""
    @Published var sizeText = ""
    @Published var abvText = ""
    private(set) var userEdited = false

    private let analyzer: DrinkAnalyzer
    private var lastRequest: AnalysisRequest?
    private var suppressRecompute = false

    init(analyzer: DrinkAnalyzer) { self.analyzer = analyzer }

    var question: ServingQuestion? {
        if case .needsAnswer(let q, _) = plan { return q }
        if case .wholeByDefault = plan { return .wholeContainer }
        return nil
    }
    private var identified: IdentifiedDrink? {
        switch plan {
        case .needsAnswer(_, let d): return d
        case .wholeByDefault(let d, _): return d
        default: return nil
        }
    }
    var containerSizeMl: Double? { identified?.sizeMl }

    // MARK: analysis

    func analyze(_ request: AnalysisRequest) async {
        lastRequest = request
        stage = .analyzing
        do {
            let result = try await analyzeDrink(using: analyzer, request: request)
            begin(plan: DrinkLogging.plan(result))
        } catch let AnalyzerError.service(message) {
            stage = .failed("Could not reach the analysis service: \(message)")
        } catch AnalyzerError.noSavedResponse(let id) {
            stage = .failed("No saved replay response for \(id).")
        } catch {
            stage = .failed("Could not analyze this photo: \(error)")
        }
    }

    func retry() async { if let r = lastRequest { await analyze(r) } }
    func startOver() { stage = .picking; plan = nil; draft = nil }

    private func begin(plan: LogPlan) {
        self.plan = plan
        suppressRecompute = true
        packCount = identified?.packCount ?? 1
        servings = 1; useCustomAmount = false; customAmountText = ""; customUnit = .ml; lowerChoice = .whole
        packConfirmed = false; servingsConfirmed = false
        suppressRecompute = false
        switch plan {
        case .ready(let d), .wholeByDefault(_, let d): draft = d
        case .needsAnswer: draft = nil
        }
        refreshFields()
        stage = .review
    }

    // MARK: answers

    /// The answer the current inputs represent, or nil if the question is still open.
    var currentAnswer: ServingAnswer? {
        guard let q = question else { return nil }
        let custom: ServingAnswer? = Double(customAmountText).map { customUnit == .ml ? .customMl($0) : .customFlOz($0) }
        switch q {
        case .packCount:
            if useCustomAmount { return custom }
            return packConfirmed ? .containers(packCount) : nil
        case .shotsOrGlasses:
            return useCustomAmount ? custom : (servingsConfirmed ? .servings(servings) : nil)
        case .wholeContainer:
            switch lowerChoice {
            case .whole: return .wholeContainer
            case .half: return .fractionOfContainer(0.5)
            case .custom: return custom
            }
        }
    }
    // The user must act on a required question; prefilled pack counts count as acting only once confirmed.
    @Published var packConfirmed = false { didSet { recompute() } }
    @Published var servingsConfirmed = false { didSet { recompute() } }

    private func recompute() {
        guard !suppressRecompute, let drink = identified else { return }
        if let answer = currentAnswer { draft = DrinkLogging.draft(drink, answer: answer) } else { draft = nil }
        refreshFields()
    }

    private func refreshFields() {
        nameText = draft?.name ?? DrinkLogging.unsureDraft().name
        sizeText = draft?.sizeMl.map { Self.format($0) } ?? ""
        abvText = draft?.abvPercent.map { Self.format($0) } ?? ""
        userEdited = false
    }

    func userChangedField() { userEdited = true }

    // MARK: result

    /// The drink to log, or nil while a question is open or an edit is invalid.
    var finalDraft: DrinkDraft? {
        guard let base = draft else { return nil }
        guard userEdited else { return base }
        return DrinkLogging.correct(base, name: nameText, sizeMl: Double(sizeText), abvPercent: Double(abvText))
    }

    var standardDrinksText: String? {
        guard let g = finalDraft?.grams else { return nil }
        return String(format: "about %.1f standard drinks", g / BACKit.standardDrinkGrams)   // display only
    }

    var badgeText: String? {
        guard let f = finalDraft?.flag else { return nil }
        switch f {
        case .none: return nil
        case .lowConfidence: return "Low confidence. Check the details."
        case .unsure: return "Estimated as one standard drink. Edit if you know more."
        }
    }

    private static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: "\\.?0+$", with: "", options: .regularExpression)
    }
}
