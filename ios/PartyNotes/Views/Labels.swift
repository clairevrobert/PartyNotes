import SwiftUI
import BACKit

extension BACLabel {
    /// The words shown for a level (the same words as the Home screen and the party).
    var displayName: String {
        switch self {
        case .sober: return "Sober"
        case .buzzed: return "Buzzed"
        case .tipsy: return "Tipsy"
        case .drunk: return "Drunk"
        case .veryDrunk: return "Very drunk"
        case .blackoutRisk: return "Blackout risk"
        case .dangerous: return "Dangerous"
        }
    }
}
