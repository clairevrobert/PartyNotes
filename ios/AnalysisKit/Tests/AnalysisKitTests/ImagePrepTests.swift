import XCTest
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
@testable import AnalysisKit

/// On-device prep before upload: longest side 1024 px, never upscale, orientation fixed,
/// JPEG, and no metadata (EXIF/GPS).
final class ImagePrepTests: XCTestCase {
    /// Makes a JPEG with real GPS + EXIF + orientation metadata.
    private func makeJPEG(width: Int, height: Int, orientation: Int = 1) throws -> Data {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 4, height: height / 4))
        let image = ctx.makeImage()!
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 30.2849, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 97.7341, kCGImagePropertyGPSLongitudeRef: "W",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:11:30 21:15:00",
                kCGImagePropertyExifLensMake: "TestLens",
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "TestMake", kCGImagePropertyTIFFModel: "TestModel",
            ],
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private func properties(_ data: Data) -> [CFString: Any]? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
    }

    private func size(_ data: Data) -> (w: Int, h: Int)? {
        guard let p = properties(data), let w = p[kCGImagePropertyPixelWidth] as? Int,
              let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    func testTestImageReallyCarriesGPS() throws {
        // guards against a vacuous "no GPS" check below
        let input = try makeJPEG(width: 400, height: 300)
        XCTAssertNotNil(properties(input)?[kCGImagePropertyGPSDictionary])
        XCTAssertNotNil(properties(input)?[kCGImagePropertyExifDictionary])
    }

    func testOutputHasNoGPSOrExifMetadata() throws {
        let out = try ImagePrep.prepare(try makeJPEG(width: 2000, height: 1000))
        let p = properties(out)
        XCTAssertNotNil(p, "output must be a readable image")
        XCTAssertNil(p?[kCGImagePropertyGPSDictionary], "GPS must be dropped")
        XCTAssertNil(p?[kCGImagePropertyExifDictionary], "EXIF must be dropped")
        let tiff = p?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFMake])
        XCTAssertNil(tiff?[kCGImagePropertyTIFFModel])
        // raw bytes: no EXIF APP1 header and none of the planted values
        let raw = String(decoding: out, as: UTF8.self)
        XCTAssertFalse(raw.contains("Exif"))
        XCTAssertFalse(raw.contains("TestMake"))
        XCTAssertFalse(raw.contains("TestLens"))
    }

    func testOutputIsJPEG() throws {
        let out = try ImagePrep.prepare(try makeJPEG(width: 640, height: 480))
        XCTAssertEqual(Array(out.prefix(3)), [0xFF, 0xD8, 0xFF])
        let src = CGImageSourceCreateWithData(out as CFData, nil)!
        XCTAssertEqual(CGImageSourceGetType(src) as String?, UTType.jpeg.identifier)
    }

    func testLargeLandscapeIsScaledToLongestSide1024() throws {
        let s = size(try ImagePrep.prepare(try makeJPEG(width: 3000, height: 2000)))
        XCTAssertEqual(s?.w, 1024)
        XCTAssertEqual(s?.h ?? 0, 683, accuracy: 1)      // 2000 * 1024 / 3000 = 682.7
    }

    func testLargePortraitIsScaledToLongestSide1024() throws {
        let s = size(try ImagePrep.prepare(try makeJPEG(width: 2000, height: 3000)))
        XCTAssertEqual(s?.h, 1024)
        XCTAssertEqual(s?.w ?? 0, 683, accuracy: 1)
    }

    func testSmallImageIsNeverUpscaled() throws {
        let s = size(try ImagePrep.prepare(try makeJPEG(width: 300, height: 200)))
        XCTAssertEqual(s?.w, 300)
        XCTAssertEqual(s?.h, 200)
    }

    func testImageExactly1024IsUnchangedInSize() throws {
        let s = size(try ImagePrep.prepare(try makeJPEG(width: 1024, height: 768)))
        XCTAssertEqual(s?.w, 1024)
        XCTAssertEqual(s?.h, 768)
    }

    func testOrientationIsAppliedAndTagRemoved() throws {
        // stored 2000x1000 with orientation 6 (rotate 90 CW) displays as 1000 wide x 2000 tall,
        // so the 1024 px longest side is the height: about 512 x 1024.
        let out = try ImagePrep.prepare(try makeJPEG(width: 2000, height: 1000, orientation: 6))
        let s = size(out)
        XCTAssertEqual(s?.h, 1024)
        XCTAssertEqual(s?.w ?? 0, 512, accuracy: 1)
        let orientation = properties(out)?[kCGImagePropertyOrientation] as? Int
        XCTAssertTrue(orientation == nil || orientation == 1, "orientation tag must not remain")
    }

    func testSmallRotatedImageKeepsPixelCountButSwapsAxes() throws {
        let s = size(try ImagePrep.prepare(try makeJPEG(width: 400, height: 200, orientation: 8)))
        XCTAssertEqual(s?.w, 200)
        XCTAssertEqual(s?.h, 400)
    }

    func testNonImageDataThrows() {
        XCTAssertThrowsError(try ImagePrep.prepare(Data("not an image".utf8)))
        XCTAssertThrowsError(try ImagePrep.prepare(Data()))
    }
}
