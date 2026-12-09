import SwiftUI
import UIKit

/// A recipe photo that fills its frame, or a warm placeholder when there's no photo.
struct RecipeImage: View {
    let recipe: Recipe?
    var data: Data?
    var iconSize: CGFloat = 34

    init(recipe: Recipe, iconSize: CGFloat = 34) {
        self.recipe = recipe
        self.data = recipe.imageData
        self.iconSize = iconSize
    }

    init(data: Data?, iconSize: CGFloat = 34) {
        self.recipe = nil
        self.data = data
        self.iconSize = iconSize
    }

    var body: some View {
        Rectangle()
            .fill(.clear)
            .overlay {
                if let image = loadImage() {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Color.accentColor.opacity(0.9), Color.accentColor.opacity(0.5)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay {
                            Image(systemName: "fork.knife")
                                .font(.system(size: iconSize, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                }
            }
            .clipped()
    }

    private func loadImage() -> UIImage? {
        guard let data else { return nil }
        let key = "\(recipe?.id.uuidString ?? "draft")-\(data.count)" as NSString
        if recipe != nil, let cached = ImageCache.shared.object(forKey: key) { return cached }
        guard let image = UIImage(data: data) else { return nil }
        if recipe != nil { ImageCache.shared.setObject(image, forKey: key) }
        return image
    }
}

enum ImageCache {
    static let shared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()
}
