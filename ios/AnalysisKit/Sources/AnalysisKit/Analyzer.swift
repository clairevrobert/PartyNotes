import Foundation

/// What the analyzer needs: the prepared JPEG and, in replay mode, which saved photo it is.
public struct AnalysisRequest {
    public let jpeg: Data
    public let photoId: String?
    public init(jpeg: Data, photoId: String? = nil) { self.jpeg = jpeg; self.photoId = photoId }
}

public enum AnalyzerError: Error, Equatable {
    case invalidPhotoId
    case noSavedResponse(String)
    case unreadableSavedResponse(String)
    case service(String)               // network or function failure: offer retry or manual entry
}

/// Both analyzers return the raw response bytes; `AnalysisParser` is the only judge of them.
public protocol DrinkAnalyzer {
    func analyze(_ request: AnalysisRequest) async throws -> Data
}

/// Reads `<directory>/replay/<photoId>.json` (CONTRACTS section 2, replay layout).
/// No network, no credentials. A missing file is an error, never a silent fallback.
public struct ReplayAnalyzer: DrinkAnalyzer {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    public static func isValidPhotoId(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 80 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    public func analyze(_ request: AnalysisRequest) async throws -> Data {
        guard let id = request.photoId, Self.isValidPhotoId(id) else { throw AnalyzerError.invalidPhotoId }
        let file = directory.appendingPathComponent("replay").appendingPathComponent("\(id).json")
        guard FileManager.default.fileExists(atPath: file.path) else { throw AnalyzerError.noSavedResponse(id) }
        guard let data = try? Data(contentsOf: file) else { throw AnalyzerError.unreadableSavedResponse(id) }
        return data
    }

    /// Photo ids available in replay: the file names in `photos/` without extension, sorted.
    public func photoIds() -> [String] {
        let dir = directory.appendingPathComponent("photos")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }
            .map { ($0 as NSString).deletingPathExtension }
            .filter(Self.isValidPhotoId).sorted()
    }

    /// The photo file for an id, whatever its extension (.jpeg, .jpg, ...).
    public func photoURL(for id: String) -> URL? {
        guard Self.isValidPhotoId(id) else { return nil }
        let dir = directory.appendingPathComponent("photos")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.first { ($0 as NSString).deletingPathExtension == id }.map { dir.appendingPathComponent($0) }
    }
}

public enum AnalyzerMode: Equatable {
    case live
    case replay(directory: URL)

    /// Launch flag: `-replayDir <path to a folder with photos/ and replay/>` selects replay.
    /// Anything else is live.
    public static func from(arguments: [String]) -> AnalyzerMode {
        guard let i = arguments.firstIndex(of: "-replayDir"), i + 1 < arguments.count,
              !arguments[i + 1].isEmpty else { return .live }
        return .replay(directory: URL(fileURLWithPath: arguments[i + 1], isDirectory: true))
    }
}

/// Analyze, then parse. Throws only when no response could be obtained (network, function,
/// missing replay file). A bad response is not an error: it parses to `.unsure`.
public func analyzeDrink(using analyzer: DrinkAnalyzer, request: AnalysisRequest) async throws -> AnalysisResult {
    AnalysisParser.parse(try await analyzer.analyze(request))
}
