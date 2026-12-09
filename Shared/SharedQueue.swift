import Foundation

/// Links shared from Safari (or any app) through the share extension wait here
/// until the main app opens and imports them.
enum SharedQueue {
    static let groupID = "group.com.skistudio.recipes"
    private static let key = "pendingURLs"

    private static var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    static func add(_ url: URL) {
        var list = defaults.stringArray(forKey: key) ?? []
        if !list.contains(url.absoluteString) { list.append(url.absoluteString) }
        defaults.set(list, forKey: key)
    }

    static func takeAll() -> [URL] {
        let list = defaults.stringArray(forKey: key) ?? []
        guard !list.isEmpty else { return [] }
        defaults.removeObject(forKey: key)
        return list.compactMap(URL.init(string:))
    }

    /// First http(s) link in a piece of text.
    static func firstURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        for match in detector.matches(in: text, options: [], range: range) {
            if let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                return url
            }
        }
        return nil
    }
}
