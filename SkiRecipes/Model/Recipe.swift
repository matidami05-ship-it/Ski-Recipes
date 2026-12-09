import Foundation
import SwiftData

@Model
final class Recipe {
    var id: UUID = UUID()
    var title: String = ""
    var summary: String = ""
    @Attribute(.externalStorage) var imageData: Data?
    var ingredients: [String] = []
    var steps: [String] = []
    var servings: Int = 4
    var prepMinutes: Int = 0
    var cookMinutes: Int = 0
    var category: String = ""
    var tags: [String] = []
    var isFavorite: Bool = false
    var rating: Int = 0
    var notes: String = ""
    var sourceURL: String = ""
    var createdAt: Date = Date()
    var lastCookedAt: Date?
    var timesCooked: Int = 0

    init() {}

    var displayTitle: String { title.isEmpty ? "Untitled recipe" : title }

    var totalMinutes: Int { prepMinutes + cookMinutes }

    var timeText: String { Recipe.durationText(totalMinutes) }

    var sourceHost: String? {
        guard let host = URL(string: sourceURL)?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    func matches(_ query: String) -> Bool {
        if title.lowercased().contains(query) { return true }
        if category.lowercased().contains(query) { return true }
        if tags.contains(where: { $0.lowercased().contains(query) }) { return true }
        if ingredients.contains(where: { $0.lowercased().contains(query) }) { return true }
        return false
    }

    var shareText: String {
        var parts: [String] = [displayTitle]
        if !summary.isEmpty { parts.append(summary) }
        var meta: [String] = ["Serves \(servings)"]
        if totalMinutes > 0 { meta.append(timeText) }
        parts.append(meta.joined(separator: " · "))
        if !ingredients.isEmpty {
            parts.append("INGREDIENTS\n" + ingredients.map { RecipeText.isHeader($0) ? "\n\($0)" : "• \($0)" }.joined(separator: "\n"))
        }
        if !steps.isEmpty {
            var n = 0
            let lines = steps.map { line -> String in
                if RecipeText.isHeader(line) { return "\n\(line)" }
                n += 1
                return "\(n). \(line)"
            }
            parts.append("STEPS\n" + lines.joined(separator: "\n"))
        }
        if !notes.isEmpty { parts.append("NOTES\n" + notes) }
        if !sourceURL.isEmpty { parts.append(sourceURL) }
        return parts.joined(separator: "\n\n")
    }

    static func durationText(_ minutes: Int) -> String {
        guard minutes > 0 else { return "" }
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) min" }
        if m == 0 { return "\(h) hr" }
        return "\(h) hr \(m) min"
    }
}

enum RecipeText {
    /// A short line ending in ":" ("For the sauce:") is shown as a section heading.
    static func isHeader(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.hasSuffix(":") && t.count <= 60
    }
}

/// Editable copy of a recipe, used by the editor and the importer.
struct RecipeDraft {
    var title = ""
    var summary = ""
    var imageData: Data?
    var ingredients: [String] = []
    var steps: [String] = []
    var servings = 4
    var prepMinutes = 0
    var cookMinutes = 0
    var category = ""
    var tags: [String] = []
    var notes = ""
    var sourceURL = ""

    init() {}

    init(recipe: Recipe) {
        title = recipe.title
        summary = recipe.summary
        imageData = recipe.imageData
        ingredients = recipe.ingredients
        steps = recipe.steps
        servings = recipe.servings
        prepMinutes = recipe.prepMinutes
        cookMinutes = recipe.cookMinutes
        category = recipe.category
        tags = recipe.tags
        notes = recipe.notes
        sourceURL = recipe.sourceURL
    }

    func apply(to r: Recipe) {
        r.title = title
        r.summary = summary
        r.imageData = imageData
        r.ingredients = ingredients
        r.steps = steps
        r.servings = max(1, servings)
        r.prepMinutes = max(0, prepMinutes)
        r.cookMinutes = max(0, cookMinutes)
        r.category = category
        r.tags = tags
        r.notes = notes
        r.sourceURL = sourceURL
    }

    func makeRecipe() -> Recipe {
        let r = Recipe()
        apply(to: r)
        return r
    }

    static func placeholder(for url: URL) -> RecipeDraft {
        var d = RecipeDraft()
        let host = url.host() ?? "Saved link"
        d.title = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        d.sourceURL = url.absoluteString
        d.notes = "Couldn't read this page automatically. Tap Edit to add the ingredients and steps, or open the source link."
        return d
    }
}

struct DraftItem: Identifiable, Hashable {
    let id = UUID()
    var draft: RecipeDraft

    static func == (a: DraftItem, b: DraftItem) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum RecipeCategories {
    static let presets = ["Breakfast", "Lunch", "Dinner", "Appetizer", "Side", "Soup", "Salad",
                          "Dessert", "Baking", "Snack", "Drinks", "Sauce"]
}
