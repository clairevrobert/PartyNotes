import Foundation
import FirebaseFunctions
import AnalysisKit

/// Calls the `analyzeDrink` Cloud Function (requires sign-in). The Gemini key never reaches
/// the app; the prepared JPEG goes up as base64 in the request, so no Storage write is needed.
struct LiveAnalyzer: DrinkAnalyzer {
    func analyze(_ request: AnalysisRequest) async throws -> Data {
        let callable = Functions.functions().httpsCallable("analyzeDrink")
        callable.timeoutInterval = 60
        do {
            let result = try await callable.call(["image": request.jpeg.base64EncodedString(),
                                                  "mimeType": "image/jpeg"])
            return try JSONSerialization.data(withJSONObject: result.data)
        } catch let error as AnalyzerError {
            throw error
        } catch {
            // Network or function failure: the caller offers retry or manual entry.
            throw AnalyzerError.service(error.localizedDescription)
        }
    }
}
