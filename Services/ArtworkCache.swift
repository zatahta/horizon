import CryptoKit
import Foundation
import ImageIO
import UIKit

final class ArtworkCache: @unchecked Sendable {
    static let shared = ArtworkCache()

    private let memory = NSCache<NSString, UIImage>()
    let directory: URL

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("Artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        memory.countLimit = 180
    }

    func store(data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let key = Self.key(for: data)
        let target = directory.appendingPathComponent("\(key).jpg")
        if FileManager.default.fileExists(atPath: target.path) {
            return key
        }
        guard let image = Self.downsample(data, maxPixelSize: 1024) else { return nil }
        guard let jpeg = image.jpegData(compressionQuality: 0.84) else { return nil }
        do {
            try jpeg.write(to: target, options: .atomic)
            memory.setObject(image, forKey: key as NSString)
            return key
        } catch {
            return nil
        }
    }

    func image(for key: String?) -> UIImage? {
        guard let key, !key.isEmpty else { return nil }
        if let cached = memory.object(forKey: key as NSString) {
            return cached
        }
        let url = directory.appendingPathComponent("\(key).jpg")
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        memory.setObject(image, forKey: key as NSString)
        return image
    }

    func fileURL(for key: String) -> URL {
        directory.appendingPathComponent("\(key).jpg")
    }

    func clear() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func sizeBytes() -> Int64 {
        Self.directorySize(directory)
    }

    static func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey]), let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    private static func key(for data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func downsample(_ data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return UIImage(data: data)
        }
        return UIImage(cgImage: cgImage)
    }
}
