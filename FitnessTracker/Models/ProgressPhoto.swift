import CoreTransferable
import SwiftData
import UIKit
import UniformTypeIdentifiers

/// A progress photo attached to one calendar day. The image stays on this phone.
@Model
final class ProgressPhoto {
    var id: UUID
    /// Start of the calendar day this photo belongs to.
    var capturedOn: Date
    var createdAt: Date
    @Attribute(.externalStorage) var imageData: Data

    init(
        id: UUID = UUID(),
        capturedOn: Date,
        createdAt: Date = .now,
        imageData: Data
    ) {
        self.id = id
        self.capturedOn = capturedOn
        self.createdAt = createdAt
        self.imageData = imageData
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

enum ProgressPhotoImage {
    /// Re-encodes to a bounded JPEG so a camera original is not stored at full size.
    /// Drawing the image also drops location metadata from the source file.
    static func jpegData(from data: Data, maxDimension: CGFloat = 1600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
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
}
