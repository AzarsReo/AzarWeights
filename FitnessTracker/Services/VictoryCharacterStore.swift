import Foundation
import UIKit

/// Victory character image for the Workout Complete screen.
/// Resolution order: Documents override (user pick/drop) → bundled `Resources/Images/victory-character.jpg` → nil (drawn Arc mascot).
enum VictoryCharacterStore {
    static let fileName = "victory-character.jpg"
    static let bundleResourceName = "victory-character"
    static let maxPixelSide: CGFloat = 1024
    static let jpegQuality: CGFloat = 0.82

    static var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(fileName)
    }

    /// True when the user replaced the bundled image with a Photos/drop import.
    static var hasDocumentsOverride: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    static var hasCustomCharacter: Bool { loadImage() != nil }

    static func loadImage() -> UIImage? {
        if hasDocumentsOverride,
           let data = try? Data(contentsOf: fileURL),
           let image = UIImage(data: data) {
            return image
        }
        return loadBundledImage()
    }

    static func loadBundledImage() -> UIImage? {
        if let url = Bundle.main.url(forResource: bundleResourceName, withExtension: "jpg"),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            return image
        }
        // Asset catalog / named image fallback
        return UIImage(named: bundleResourceName)
    }

    @discardableResult
    static func save(imageData: Data) -> Bool {
        guard let image = UIImage(data: imageData),
              let normalized = downsizedJPEG(from: image) else { return false }
        do {
            try normalized.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Removes the Documents override so the bundled image shows again.
    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private static func downsizedJPEG(from image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxPixelSide ? maxPixelSide / longest : 1
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: jpegQuality)
    }
}
