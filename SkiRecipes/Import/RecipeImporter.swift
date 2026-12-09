import Foundation
import UIKit

enum ImportError: LocalizedError {
    case network(String)
    case noRecipe

    var errorDescription: String? {
        switch self {
        case .network(let message): return message
        case .noRecipe: return "Couldn't find a recipe on that page. Check the link, or add the recipe by hand."
        }
    }
}

/// Reads recipes from web pages. Almost every recipe site publishes its recipe as
/// schema.org "Recipe" JSON-LD for Google; this reads that, and falls back to the
/// page's title and photo.
enum RecipeImporter {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    static func importRecipe(from url: URL) async throws -> RecipeDraft {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.timeoutInterval = 25

        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch {
            throw ImportError.network("Couldn't open that page. Check your connection and the link.")
        }
        let (data, response) = result
        if let http = response as? HTTPURLResponse, !(200..<400).contains(http.statusCode) {
            throw ImportError.network("The website answered with error \(http.statusCode).")
        }
        let html = String(decoding: data, as: UTF8.self)
        let base = response.url ?? url

        let (parsed, imageURL) = try parse(html: html, baseURL: base)
        var draft = parsed
        draft.sourceURL = url.absoluteString
        if let imageURL {
            draft.imageData = await downloadImage(imageURL)
        }
        return draft
    }

    // MARK: - Parsing

    static func parse(html: String, baseURL: URL) throws -> (RecipeDraft, URL?) {
        for block in jsonLDBlocks(in: html) {
            let cleaned = block
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
                .trimmingCharacters(in: .whitespaces)
            guard let data = cleaned.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let recipe = findRecipe(in: json) else { continue }
            return build(from: recipe, baseURL: baseURL)
        }

        // No structured recipe: keep the title and photo so the link isn't lost.
        guard let title = meta(html, "og:title") ?? titleTag(html), !clean(title).isEmpty else {
            throw ImportError.noRecipe
        }
        var d = RecipeDraft()
        d.title = clean(title)
        d.summary = clean(meta(html, "og:description") ?? meta(html, "description") ?? "")
        d.notes = "This page didn't include its recipe in a form the app can read, so only the title and photo were saved. Tap Edit to add the ingredients and steps."
        let image = meta(html, "og:image").flatMap { URL(string: decodeEntities($0), relativeTo: baseURL)?.absoluteURL }
        return (d, image)
    }

    static func jsonLDBlocks(in html: String) -> [String] {
        matches(#"<script[^>]*application/ld\+json[^>]*>([\s\S]*?)</script>"#, in: html).compactMap { $0.first }
    }

    static func findRecipe(in json: Any) -> [String: Any]? {
        if let dict = json as? [String: Any] {
            if isRecipe(dict["@type"]) { return dict }
            for key in ["@graph", "mainEntity", "mainEntityOfPage", "itemListElement", "item"] {
                if let child = dict[key], let r = findRecipe(in: child) { return r }
            }
            return nil
        }
        if let array = json as? [Any] {
            for item in array {
                if let r = findRecipe(in: item) { return r }
            }
        }
        return nil
    }

    static func isRecipe(_ type: Any?) -> Bool {
        if let s = type as? String { return s.lowercased() == "recipe" || s.lowercased().hasSuffix("/recipe") }
        if let a = type as? [Any] { return a.contains { isRecipe($0) } }
        return false
    }

    static func build(from r: [String: Any], baseURL: URL) -> (RecipeDraft, URL?) {
        var d = RecipeDraft()
        d.title = clean(string(r["name"]) ?? string(r["headline"]) ?? "")
        d.summary = clean(string(r["description"]) ?? "")
        d.ingredients = strings(r["recipeIngredient"] ?? r["ingredients"]).map(clean).filter { !$0.isEmpty }
        d.steps = instructions(r["recipeInstructions"]).map(clean).filter { !$0.isEmpty }
        if let y = servings(r["recipeYield"] ?? r["yield"]) { d.servings = y }

        let prep = minutes(string(r["prepTime"]))
        let cook = minutes(string(r["cookTime"]))
        let total = minutes(string(r["totalTime"]))
        d.prepMinutes = prep
        d.cookMinutes = cook
        if prep == 0 && cook == 0 && total > 0 { d.cookMinutes = total }
        if prep > 0 && cook == 0 && total > prep { d.cookMinutes = total - prep }

        let category = strings(r["recipeCategory"]).map(clean).first ?? ""
        d.category = matchPreset(category)

        var tags = strings(r["recipeCuisine"]).map(clean)
        tags += strings(r["keywords"]).flatMap { $0.split(separator: ",").map { clean(String($0)) } }
        var seen = Set<String>()
        d.tags = Array(tags.filter { !$0.isEmpty && $0.count <= 24 && seen.insert($0.lowercased()).inserted }.prefix(6))

        let image = imageURL(r["image"]).flatMap { URL(string: decodeEntities($0), relativeTo: baseURL)?.absoluteURL }
        return (d, image)
    }

    private static func matchPreset(_ category: String) -> String {
        guard !category.isEmpty else { return "" }
        let lower = category.lowercased()
        let map: [(String, String)] = [
            ("breakfast", "Breakfast"), ("brunch", "Breakfast"), ("lunch", "Lunch"), ("dinner", "Dinner"),
            ("main", "Dinner"), ("entree", "Dinner"), ("entrée", "Dinner"), ("appetizer", "Appetizer"),
            ("starter", "Appetizer"), ("side", "Side"), ("soup", "Soup"), ("stew", "Soup"), ("salad", "Salad"),
            ("dessert", "Dessert"), ("bread", "Baking"), ("baking", "Baking"), ("cookie", "Baking"),
            ("snack", "Snack"), ("drink", "Drinks"), ("beverage", "Drinks"), ("cocktail", "Drinks"), ("sauce", "Sauce"),
        ]
        for (key, value) in map where lower.contains(key) { return value }
        return category.count <= 20 ? category.capitalized : ""
    }

    // MARK: - JSON helpers

    static func string(_ value: Any?) -> String? {
        guard let v = value else { return nil }
        switch v {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        case let a as [Any]: return a.lazy.compactMap { string($0) }.first
        case let d as [String: Any]: return string(d["@value"] ?? d["text"] ?? d["name"])
        default: return nil
        }
    }

    static func strings(_ v: Any?) -> [String] {
        if let s = v as? String { return [s] }
        if let a = v as? [Any] { return a.compactMap { string($0) } }
        if let one = string(v) { return [one] }
        return []
    }

    static func instructions(_ v: Any?) -> [String] {
        if let s = v as? String {
            let withBreaks = replace(#"</li>|</p>|<br\s*/?>"#, in: s, with: "\n")
            return withBreaks.components(separatedBy: .newlines)
        }
        if let a = v as? [Any] { return a.flatMap { instructions($0) } }
        if let d = v as? [String: Any] {
            if let items = d["itemListElement"] {
                let inner = instructions(items)
                if let name = string(d["name"]).map(clean), !name.isEmpty, isType(d, "HowToSection") {
                    return [name.hasSuffix(":") ? name : name + ":"] + inner
                }
                return inner
            }
            if let t = string(d["text"]) ?? string(d["name"]) ?? string(d["description"]) { return instructions(t) }
        }
        return []
    }

    private static func isType(_ d: [String: Any], _ name: String) -> Bool {
        if let s = d["@type"] as? String { return s == name }
        if let a = d["@type"] as? [String] { return a.contains(name) }
        return false
    }

    static func servings(_ v: Any?) -> Int? {
        if let n = v as? NSNumber { return n.intValue > 0 ? n.intValue : nil }
        if let a = v as? [Any] {
            for item in a { if let s = servings(item) { return s } }
            return nil
        }
        if let s = v as? String, let first = matches(#"(\d+)"#, in: s).first?.first, let n = Int(first), n > 0, n < 500 {
            return n
        }
        return nil
    }

    /// ISO 8601 durations like "PT1H30M" or "P0DT0H20M", or plain "20 minutes".
    static func minutes(_ v: String?) -> Int {
        guard let raw = v?.uppercased().trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return 0 }
        if raw.hasPrefix("P") {
            let parts = raw.components(separatedBy: "T")
            var total = 0.0
            if let day = matches(#"(\d+(?:\.\d+)?)D"#, in: parts[0]).first?.first, let n = Double(day) { total += n * 1440 }
            if parts.count > 1 {
                if let h = matches(#"(\d+(?:\.\d+)?)H"#, in: parts[1]).first?.first, let n = Double(h) { total += n * 60 }
                if let m = matches(#"(\d+(?:\.\d+)?)M"#, in: parts[1]).first?.first, let n = Double(m) { total += n }
            }
            return Int(total.rounded())
        }
        var total = 0
        if let h = matches(#"(\d+)\s*(?:H|HR|HRS|HOUR|HOURS)\b"#, in: raw).first?.first, let n = Int(h) { total += n * 60 }
        if let m = matches(#"(\d+)\s*(?:M|MIN|MINS|MINUTE|MINUTES)\b"#, in: raw).first?.first, let n = Int(m) { total += n }
        return total
    }

    static func imageURL(_ v: Any?) -> String? {
        if let s = v as? String { return s }
        if let a = v as? [Any] {
            for item in a { if let u = imageURL(item) { return u } }
            return nil
        }
        if let d = v as? [String: Any] { return string(d["url"]) ?? string(d["contentUrl"]) ?? string(d["@id"]) }
        return nil
    }

    // MARK: - HTML helpers

    static func meta(_ html: String, _ name: String) -> String? {
        for tag in matches(#"<meta\b[^>]*>"#, in: html, group: 0) {
            let lower = tag.lowercased()
            guard lower.contains("property=\"\(name)\"") || lower.contains("property='\(name)'")
                || lower.contains("name=\"\(name)\"") || lower.contains("name='\(name)'") else { continue }
            if let content = matches(#"content\s*=\s*"([^"]*)""#, in: tag).first?.first
                ?? matches(#"content\s*=\s*'([^']*)'"#, in: tag).first?.first {
                return content
            }
        }
        return nil
    }

    static func titleTag(_ html: String) -> String? {
        matches(#"<title[^>]*>([\s\S]*?)</title>"#, in: html).first?.first
    }

    /// Decodes entities, strips tags and tidies whitespace.
    static func clean(_ s: String) -> String {
        var t = decodeEntities(s)
        t = replace(#"<[^>]+>"#, in: t, with: " ")
        t = decodeEntities(t)
        t = replace(#"\s+"#, in: t, with: " ")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "frac12": "½", "frac14": "¼",
        "frac34": "¾", "frac13": "⅓", "frac23": "⅔", "frac18": "⅛", "deg": "°", "ndash": "–", "mdash": "—",
        "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "hellip": "…", "eacute": "é", "egrave": "è",
        "ecirc": "ê", "aacute": "á", "agrave": "à", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ",
        "uuml": "ü", "ouml": "ö", "auml": "ä", "ccedil": "ç", "times": "×", "reg": "®", "copy": "©", "trade": "™",
    ]

    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        guard let regex = try? NSRegularExpression(pattern: #"&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]*);"#) else { return s }
        let ns = s as NSString
        var result = ""
        var last = 0
        for m in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let body = ns.substring(with: m.range(at: 1))
            var replacement: String?
            if body.hasPrefix("#x") || body.hasPrefix("#X") {
                if let code = UInt32(body.dropFirst(2), radix: 16), let scalar = Unicode.Scalar(code) { replacement = String(Character(scalar)) }
            } else if body.hasPrefix("#") {
                if let code = UInt32(body.dropFirst()), let scalar = Unicode.Scalar(code) { replacement = String(Character(scalar)) }
            } else {
                replacement = namedEntities[body.lowercased()]
            }
            result += replacement ?? ns.substring(with: m.range)
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }

    /// All matches of a pattern; each match's capture groups (group 1 onward).
    static func matches(_ pattern: String, in s: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return regex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<max(1, m.numberOfRanges)).compactMap { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
        }
    }

    static func matches(_ pattern: String, in s: String, group: Int) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return regex.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let r = m.range(at: group)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    static func replace(_ pattern: String, in s: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return s }
        return regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: template)
    }

    // MARK: - Images

    static func downloadImage(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 25
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return ImageTools.compressed(data)
    }
}

enum ImageTools {
    /// Shrinks a photo to a sensible size for storage.
    static func compressed(_ data: Data, maxDimension: CGFloat = 1400) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
