import XCTest
@testable import AnalysisKit

final class ReplayTests: XCTestCase {
    private func makeDir(replay: [String: String], photos: [String] = []) throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("replay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d.appendingPathComponent("replay"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: d.appendingPathComponent("photos"), withIntermediateDirectories: true)
        for (n, c) in replay { try c.write(to: d.appendingPathComponent("replay/\(n).json"), atomically: true, encoding: .utf8) }
        for p in photos { try Data([1]).write(to: d.appendingPathComponent("photos/\(p)")) }
        return d
    }

    func testReplayReturnsSavedBytesAndParses() async throws {
        let saved = String(decoding: responseJSON(["brand": "Saved Brand", "productName": "Saved Brand"]), as: UTF8.self)
        let dir = try makeDir(replay: ["01_a": saved])
        let result = try await analyzeDrink(using: ReplayAnalyzer(directory: dir),
                                            request: AnalysisRequest(jpeg: Data(), photoId: "01_a"))
        guard case .identified(let d) = result else { return XCTFail() }
        XCTAssertEqual(d.brand, "Saved Brand")
    }

    func testMissingSavedResponseIsAnErrorNotAFallback() async throws {
        let dir = try makeDir(replay: [:])
        do {
            _ = try await ReplayAnalyzer(directory: dir).analyze(AnalysisRequest(jpeg: Data(), photoId: "nope"))
            XCTFail("should throw")
        } catch { XCTAssertEqual(error as? AnalyzerError, .noSavedResponse("nope")) }
    }

    func testBadOrMissingPhotoIdAndTraversalAreRejected() async throws {
        let dir = try makeDir(replay: [:])
        for id in [nil, "", "../secret", "a/b", "a b", "x.json"] as [String?] {
            do {
                _ = try await ReplayAnalyzer(directory: dir).analyze(AnalysisRequest(jpeg: Data(), photoId: id))
                XCTFail("should throw for \(String(describing: id))")
            } catch { XCTAssertEqual(error as? AnalyzerError, .invalidPhotoId) }
        }
    }

    func testGarbageSavedResponseParsesToUnsure() async throws {
        let dir = try makeDir(replay: ["bad": "this is not json"])
        let result = try await analyzeDrink(using: ReplayAnalyzer(directory: dir),
                                            request: AnalysisRequest(jpeg: Data(), photoId: "bad"))
        XCTAssertTrue(result.isUnsure)
    }

    func testPhotoIdsMatchByStemWhateverTheExtension() throws {
        let dir = try makeDir(replay: [:], photos: ["02_b.jpeg", "01_a.jpg", ".DS_Store", "03_c.JPG"])
        let r = ReplayAnalyzer(directory: dir)
        XCTAssertEqual(r.photoIds(), ["01_a", "02_b", "03_c"])
        XCTAssertEqual(r.photoURL(for: "02_b")?.lastPathComponent, "02_b.jpeg")
        XCTAssertNil(r.photoURL(for: "../x"))
        XCTAssertNil(r.photoURL(for: "missing"))
    }

    func testLaunchFlagChoosesTheAnalyzer() {
        XCTAssertEqual(AnalyzerMode.from(arguments: ["app"]), .live)
        XCTAssertEqual(AnalyzerMode.from(arguments: ["app", "-replayDir"]), .live)      // flag without a value
        XCTAssertEqual(AnalyzerMode.from(arguments: ["app", "-replayDir", ""]), .live)
        XCTAssertEqual(AnalyzerMode.from(arguments: ["app", "-replayDir", "/tmp/x"]),
                       .replay(directory: URL(fileURLWithPath: "/tmp/x", isDirectory: true)))
    }
}
