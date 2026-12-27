import CoreTransferable
import SwiftData
import UIKit
import UniformTypeIdentifiers

enum ProgressMediaKind: String {
    case photo
    case video
}

/// A progress photo or video attached to one calendar day. Media stays on this phone.
@Model
final class ProgressPhoto {
    var id: UUID
    /// Start of the calendar day this item belongs to.
    var capturedOn: Date
    var createdAt: Date
    /// JPEG still: the photo itself, or a poster frame for a video.
    @Attribute(.externalStorage) var imageData: Data
    /// `"photo"` (default) or `"video"`. Older rows omit this and read as photos.
    var kindRaw: String = ProgressMediaKind.photo.rawValue
    /// Filename under Documents/ProgressVideos when `kind` is video.
    var videoFileName: String?
    var ownerUID: String = ""

    var kind: ProgressMediaKind {
        ProgressMediaKind(rawValue: kindRaw) ?? .photo
    }

    var isVideo: Bool { kind == .video }

    init(
        id: UUID = UUID(),
        capturedOn: Date,
        createdAt: Date = .now,
        imageData: Data,
        kind: ProgressMediaKind = .photo,
        videoFileName: String? = nil
    ) {
        self.id = id
        self.capturedOn = capturedOn
        self.createdAt = createdAt
        self.imageData = imageData
        self.kindRaw = kind.rawValue
        self.videoFileName = videoFileName
        self.ownerUID = AccountScope.currentUID
    }
}

/// Image payload accepted from the photo library or a drop.
struct ImportedProgressPhoto: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            ImportedProgressPhoto(data: data)
        }
    }
}

/// Movie file copied out of the picker so the original Photos asset can stay put.
struct ImportedProgressVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
            if FileManager.default.fileExists(atPath: copy.path) {
                try FileManager.default.removeItem(at: copy)
            }
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Self(url: copy)
        }
    }
}

/// One drop payload for a calendar day: a still or a movie.
enum ImportedProgressDrop: Transferable {
    case photo(Data)
    case video(URL)

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            .photo(data)
        }
        FileRepresentation(importedContentType: .movie) { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
            if FileManager.default.fileExists(atPath: copy.path) {
                try FileManager.default.removeItem(at: copy)
            }
            try FileManager.default.copyItem(at: received.file, to: copy)
            return .video(copy)
        }
    }
}

enum ProgressPhotoImage {
    /// Upright bitmap. Camera files often store pixels sideways with an orientation tag.
    static func decodedImage(from data: Data) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return normalized(image)
    }

    /// Re-encodes to a bounded JPEG so a camera original is not stored at full size.
    /// Drawing the image also drops location metadata from the source file.
    static func jpegData(from data: Data, maxDimension: CGFloat = 1600) -> Data? {
        guard let image = decodedImage(from: data) else { return nil }
        let pixelSize = CGSize(
            width: image.size.width * image.scale,
            height: image.size.height * image.scale
        )
        let longest = max(pixelSize.width, pixelSize.height)
        guard longest > 0 else { return nil }
        let ratio = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(
            width: floor(pixelSize.width * ratio),
            height: floor(pixelSize.height * ratio)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: 0.82)
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}
