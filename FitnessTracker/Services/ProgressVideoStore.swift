import AVFoundation
import Foundation
import UIKit

/// On-device files for progress videos. SwiftData keeps the poster JPEG; the movie lives here.
enum ProgressVideoStore {
    static let maxBytes: Int64 = 80 * 1024 * 1024
    static let folderName = "ProgressVideos"

    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(folderName, isDirectory: true)
    }

    static func fileURL(named fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    /// Copies the picked movie and returns a poster JPEG plus the stored filename.
    static func save(from sourceURL: URL) async -> Result<(fileName: String, posterJPEG: Data), ProgressVideoError> {
        let size = (try? sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        if size > maxBytes {
            return .failure(.tooLarge)
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            excludeFromBackup(directory)

            let ext = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension
            let fileName = "\(UUID().uuidString).\(ext)"
            let dest = fileURL(named: fileName)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            protect(dest)

            guard let poster = await posterJPEG(for: dest) else {
                try? FileManager.default.removeItem(at: dest)
                return .failure(.unreadable)
            }
            return .success((fileName, poster))
        } catch {
            return .failure(.unreadable)
        }
    }

    static func delete(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        try? FileManager.default.removeItem(at: fileURL(named: fileName))
    }

    static func deleteAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func posterJPEG(for url: URL) async -> Data? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1600, height: 1600)
        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        do {
            let cgImage = try await generator.image(at: time).image
            let image = UIImage(cgImage: cgImage)
            guard let data = image.jpegData(compressionQuality: 0.82) else { return nil }
            return ProgressPhotoImage.jpegData(from: data) ?? data
        } catch {
            return nil
        }
    }

    private static func excludeFromBackup(_ url: URL) {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
    }

    private static func protect(_ url: URL) {
        excludeFromBackup(url)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
    }
}

enum ProgressVideoError: Error {
    case tooLarge
    case unreadable

    var message: String {
        switch self {
        case .tooLarge:
            return "That video is too large to keep on this phone. Pick a shorter clip."
        case .unreadable:
            return "That file isn’t a video this phone can save."
        }
    }
}
