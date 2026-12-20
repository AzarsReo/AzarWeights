import Foundation
import UIKit

/// One bundled (or Documents) victory character with its finish-line sayings.
struct VictoryCharacterDefinition: Identifiable, Hashable {
    /// Stable id used for randomization (e.g. `"zoro"`).
    let id: String
    /// Bundle resource base name without extension (e.g. `"zoro"` for `zoro.jpeg`).
    let resourceName: String
    /// Tried in order; first match in the bundle wins.
    let extensions: [String]
    let displayName: String
    /// Lines tied to this image. One is chosen at random when the character appears.
    let sayings: [String]

    init(
        id: String,
        resourceName: String? = nil,
        extensions: [String] = ["jpeg", "jpg", "png"],
        displayName: String,
        sayings: [String]
    ) {
        self.id = id
        self.resourceName = resourceName ?? id
        self.extensions = extensions
        self.displayName = displayName
        self.sayings = sayings
    }
}

/// What the Workout Complete stage should show for one finish.
struct VictoryMoment {
    let characterID: String
    let displayName: String
    let saying: String
    let image: UIImage?
    /// Drawn Arc mascot when no JPEG could be loaded.
    var usesDrawnMascot: Bool { image == nil }
}

/// Catalog + load/randomize victory characters.
///
/// **Add a character:** drop `name.jpeg` (or `.jpg`) into `Resources/Images/`,
/// then append a `VictoryCharacterDefinition` in `bundledCharacters` with its sayings.
enum VictoryCharacterStore {
    static let maxPixelSide: CGFloat = 1024
    static let jpegQuality: CGFloat = 0.82
    private static let customFileName = "victory-character-custom.jpg"
    private static let lastCharacterIDKey = "victory.lastCharacterID"

    /// Bundled roster. Extend this list as you add JPEGs.
    static let bundledCharacters: [VictoryCharacterDefinition] = [
        VictoryCharacterDefinition(
            id: "zoro",
            displayName: "Zoro",
            sayings: ["Nothing Happened"]
        ),
        VictoryCharacterDefinition(
            id: "goku-vegeta",
            displayName: "Goku and Vegeta",
            sayings: ["niceth!"]
        ),
        VictoryCharacterDefinition(
            id: "gojo",
            displayName: "Gojo",
            sayings: ["Jeez. What a pain in the ass."]
        ),
    ]

    static let customCharacterID = "custom"

    static var customDefinition: VictoryCharacterDefinition {
        let name = UserDefaults.standard.string(forKey: SettingsKeys.victoryCharacterName)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let label = (name?.isEmpty == false) ? name! : "Your champ"
        return VictoryCharacterDefinition(
            id: customCharacterID,
            resourceName: customFileName,
            extensions: ["jpg"],
            displayName: label,
            sayings: [
                "You finished strong — congrats!",
                "That PR is yours. Incredible!",
            ]
        )
    }

    static var customFileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(customFileName)
    }

    static var hasDocumentsOverride: Bool {
        FileManager.default.fileExists(atPath: customFileURL.path)
    }

    /// Definitions that currently have a loadable image (plus Arc fallback is separate).
    static func availableCharacters() -> [VictoryCharacterDefinition] {
        var list = bundledCharacters.filter { loadImage(for: $0) != nil }
        if hasDocumentsOverride {
            list.append(customDefinition)
        }
        return list
    }

    /// Picks a random available character and one of its sayings.
    /// Avoids repeating the previous character when at least two are available.
    static func randomMoment(preferPRSaying: Bool = false) -> VictoryMoment {
        let available = availableCharacters()
        guard !available.isEmpty else {
            return arcFallback(preferPRSaying: preferPRSaying)
        }

        let defaults = UserDefaults.standard
        let lastID = defaults.string(forKey: lastCharacterIDKey)
        let pool: [VictoryCharacterDefinition]
        if available.count > 1, let lastID {
            let withoutLast = available.filter { $0.id != lastID }
            pool = withoutLast.isEmpty ? available : withoutLast
        } else {
            pool = available
        }

        let chosen = pool.randomElement()!
        defaults.set(chosen.id, forKey: lastCharacterIDKey)

        let image = loadImage(for: chosen)
        let saying = pickSaying(from: chosen, preferPRSaying: preferPRSaying)
        return VictoryMoment(
            characterID: chosen.id,
            displayName: chosen.displayName,
            saying: saying,
            image: image
        )
    }

    static func loadImage(for character: VictoryCharacterDefinition) -> UIImage? {
        if character.id == customCharacterID {
            guard hasDocumentsOverride,
                  let data = try? Data(contentsOf: customFileURL),
                  let image = UIImage(data: data) else { return nil }
            return image
        }
        for ext in character.extensions {
            if let url = Bundle.main.url(forResource: character.resourceName, withExtension: ext),
               let data = try? Data(contentsOf: url),
               let image = UIImage(data: data) {
                return image
            }
        }
        return UIImage(named: character.resourceName)
    }

    /// Preview helper for Settings (first bundled, else custom, else nil).
    static func loadImage() -> UIImage? {
        if let first = availableCharacters().first {
            return loadImage(for: first)
        }
        return nil
    }

    @discardableResult
    static func save(imageData: Data) -> Bool {
        guard let image = UIImage(data: imageData),
              let normalized = downsizedJPEG(from: image) else { return false }
        do {
            try normalized.write(to: customFileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: customFileURL)
    }

    private static func pickSaying(
        from character: VictoryCharacterDefinition,
        preferPRSaying: Bool
    ) -> String {
        let sayings = character.sayings
        guard !sayings.isEmpty else { return "Congrats!" }
        // Custom override: prefer the PR line when finishing with PRs.
        if character.id == customCharacterID, preferPRSaying, sayings.count > 1 {
            return sayings[1]
        }
        return sayings.randomElement() ?? sayings[0]
    }

    private static func arcFallback(preferPRSaying: Bool) -> VictoryMoment {
        VictoryMoment(
            characterID: "arc",
            displayName: "Arc",
            saying: preferPRSaying
                ? "You earned that PR. Lock it in."
                : "Session sealed. Let's go again.",
            image: nil
        )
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
