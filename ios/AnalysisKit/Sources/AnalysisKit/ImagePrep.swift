import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

public enum ImagePrepError: Error { case unreadableImage, encodeFailed }

/// On-device prep before upload: longest side at most 1024 px (never upscaled),
/// orientation applied, re-encoded as JPEG, and all metadata (EXIF, GPS, TIFF) dropped.
public enum ImagePrep {
    public static let maxSide = 1024
    public static let jpegQuality = 0.8

    public static func prepare(_ imageData: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else {
            throw ImagePrepError.unreadableImage
        }
        // The longest side is the same before and after rotation, so the cap is safe;
        // never ask for more pixels than the original has.
        let target = min(maxSide, max(w, h))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,      // bakes the orientation into the pixels
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: target,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImagePrepError.unreadableImage
        }
        // Encode with only a quality setting: no EXIF, GPS, TIFF, or orientation properties.
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ImagePrepError.encodeFailed
        }
        CGImageDestinationAddImage(dest, image,
                                   [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ImagePrepError.encodeFailed }
        return try stripMetadataSegments(out as Data)
    }

    /// ImageIO still writes a small EXIF block (ColorSpace, pixel size) into every JPEG.
    /// Remove every marker segment before the image data except JFIF (APP0), the ICC color
    /// profile (APP2), and the structural tables, so no EXIF, XMP, or comment survives.
    static func stripMetadataSegments(_ jpeg: Data) throws -> Data {
        let b = [UInt8](jpeg)
        guard b.count > 4, b[0] == 0xFF, b[1] == 0xD8 else { throw ImagePrepError.encodeFailed }
        var out: [UInt8] = [0xFF, 0xD8]
        var i = 2
        while i + 4 <= b.count {
            guard b[i] == 0xFF else { throw ImagePrepError.encodeFailed }
            let marker = b[i + 1]
            if marker == 0xFF { i += 1; continue }                       // fill byte
            if marker == 0xDA { out.append(contentsOf: b[i...]); return Data(out) }   // start of scan: copy the rest
            let length = Int(b[i + 2]) << 8 | Int(b[i + 3])
            guard length >= 2, i + 2 + length <= b.count else { throw ImagePrepError.encodeFailed }
            let isMetadata = marker == 0xE1 || (0xE3...0xEF).contains(marker) || marker == 0xFE   // APP1, APP3-15, COM
            if !isMetadata { out.append(contentsOf: b[i..<(i + 2 + length)]) }
            i += 2 + length
        }
        throw ImagePrepError.encodeFailed
    }
}
