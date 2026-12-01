import Foundation

public enum ImagePrepError: Error { case notImplemented, unreadableImage, encodeFailed }

public enum ImagePrep {
    public static let maxSide = 1024
    // SKELETON: not implemented yet.
    public static func prepare(_ imageData: Data) throws -> Data { throw ImagePrepError.notImplemented }
}
